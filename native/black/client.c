/* Small POSIX client for LuaJIT. Only the game runs in the worker.
 * A slow import or a crash cannot block the UI or exit the launcher. */
#define _DARWIN_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#include "transport.h"
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/wait.h>
#include <time.h>

struct BlackConnection {
    int fd, busy, lock;
    pid_t pid;
    size_t read, needed;
    BlackFrame header;
    unsigned char body[4 * BLACK_SAMPLES + 2 * BLACK_SCREEN + BLACK_EXTRA];
};

uint32_t black_protocol(void) { return BLACK_PROTOCOL; }

BlackConnection *black_open(const char *core, const char *profile, const char *data,
                            const char *rom, const char *log, int resume)
{
    BlackConnection *c = calloc(1, sizeof *c);
    int pair[2], err;
    posix_spawn_file_actions_t actions;
    /* The worker has no need for the launcher's credentials or for any
     * settings/saves belonging to an independent installation of Eidos. */
    char home[4096], user[4096], data_home[4096], zone[1024];
    char *env[] = {home, user, data_home, "PATH=/usr/bin:/bin",
                   "EIDOS_NO_LINK=1", zone, NULL};
    const char *tz = getenv("TZ");
    if (!profile || strlen(profile) > sizeof home - 32) {
        free(c);
        return NULL;
    }
    snprintf(home, sizeof home, "EIDOS_HOME=%s", profile);
    snprintf(user, sizeof user, "EIDOS_USER_DIR=%s", profile);
    snprintf(data_home, sizeof data_home, "HOME=%s", profile);
    if (tz) snprintf(zone, sizeof zone, "TZ=%s", tz);
    else env[5] = NULL;
    char *argv[] = {(char *)core, resume ? "--recomp-continue" : "--recomp", "--no-window", "--two-screens",
        "--frames", "9223372036854775807", "--profile-dir", (char *)profile,
        "--no-hook", "title_settings", "--no-hook", "ingame_settings",
        "--game", "black", "--data-root", (char *)data,
        rom && *rom ? "--rom" : NULL, (char *)rom, NULL};
    if (!c || socketpair(AF_UNIX, SOCK_STREAM, 0, pair) != 0) {
        free(c);
        return NULL;
    }
    /* Two independent launches must not share a writable cartridge. Hold
     * the lock until the worker has finished its last disk operation. */
    char guard[4096];
    snprintf(guard, sizeof guard, "%s/.session.lock", profile);
    c->lock = open(guard, O_CREAT | O_WRONLY | O_CLOEXEC, 0600);
    if (c->lock < 0 || flock(c->lock, LOCK_EX | LOCK_NB) < 0) goto fail;
    /* Ensure the pipe endpoints cannot overlap a standard stream even
     * when LÖVE was launched with closed standard descriptors. */
    for (int i = 0; i < 2; ++i) {
        if (pair[i] < 3) {
            int newfd = fcntl(pair[i], F_DUPFD, 3);
            if (newfd < 0) goto fail;
            close(pair[i]);
            pair[i] = newfd;
        }
        if (fcntl(pair[i], F_SETFD, FD_CLOEXEC) < 0) goto fail;
        black_socket(pair[i]);
    }
    if (posix_spawn_file_actions_init(&actions)) goto fail;
    err = posix_spawn_file_actions_adddup2(&actions, pair[1], STDIN_FILENO)
       || posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, log,
                                          O_CREAT | O_WRONLY | O_TRUNC, 0600)
       || posix_spawn_file_actions_adddup2(&actions, STDERR_FILENO, STDOUT_FILENO)
       || posix_spawn(&c->pid, core, &actions, NULL, argv, env);
    posix_spawn_file_actions_destroy(&actions);
    if (err) goto fail;
    close(pair[1]);
    c->fd = pair[0];
    return c;
fail:
    if (c->lock >= 0) close(c->lock);
    close(pair[0]);
    close(pair[1]);
    free(c);
    return NULL;
}

int black_send(BlackConnection *c, const BlackInput *input)
{
    if (!c || c->busy || !input || input->protocol != BLACK_PROTOCOL) return -1;
    if (input->radio_size > BLACK_RADIO) return -1;
    if (black_write(c->fd, input, sizeof *input - BLACK_RADIO + input->radio_size)) return -1;
    c->busy = 1;
    c->read = 0;
    c->needed = sizeof c->header;
    return 0;
}

/* Return 1 when complete, 0 while running, or <0 on a broken connection.
 * Preserve partial reads across calls. No pointers into Lua survive a call. */
int black_receive(BlackConnection *c, BlackFrame *output,
                  void *top, void *bottom, void *pcm, void *extra, int wait_ms)
{
    if (!c || !c->busy || !output) return -1;
    BlackFrame *f = &c->header;
    while (c->read < c->needed) {
        int header = c->read < sizeof *f;
        unsigned char *p = header ? (unsigned char *)f + c->read
                                  : c->body + (c->read - sizeof *f);
        ssize_t n = recv(c->fd, p, c->needed - c->read, MSG_DONTWAIT);
        if (n < 0 && errno == EINTR) continue;
        if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
            struct pollfd fd = { c->fd, POLLIN, 0 };
            if (!wait_ms) return 0;
            int ready = poll(&fd, 1, wait_ms);
            if (ready < 0 && errno == EINTR) continue;
            if (ready <= 0) return ready;
            continue;
        }
        if (n <= 0) return -1;
        c->read += (size_t)n;
        if (header && c->read == sizeof *f) {
            if (f->protocol != BLACK_PROTOCOL || f->samples > BLACK_SAMPLES
                || f->extra > BLACK_EXTRA || f->radio_size > f->extra || f->radio_size > BLACK_RADIO
                || (f->video && f->video != BLACK_SCREEN)) return -2;
            c->needed += 4 * f->samples + 2 * f->video + f->extra;
        }
    }
    *output = *f;
    unsigned char *p = c->body;
    if (pcm) memcpy(pcm, p, 4 * f->samples);
    p += 4 * f->samples;
    if (top) memcpy(top, p, f->video);
    if (bottom) memcpy(bottom, p + f->video, f->video);
    if (extra) memcpy(extra, p + 2 * f->video, f->extra);
    c->busy = 0;
    return 1;
}

void black_close(BlackConnection *c)
{
    if (!c) return;
    /* Closing both halves wakes pending reads and writes in the core.
     * Allow the game's in-flight disk write and normal shutdown to finish. */
    shutdown(c->fd, SHUT_RDWR);
    close(c->fd);
    for (int i = 0; i < 200; ++i) {
        pid_t status = waitpid(c->pid, NULL, WNOHANG);
        if (status > 0 || (status < 0 && errno == ECHILD)) {
            close(c->lock);
            free(c);
            return;
        }
        struct timespec delay = {0, 10000000};
        nanosleep(&delay, NULL);
    }
    kill(c->pid, SIGTERM);
    while (waitpid(c->pid, NULL, 0) < 0 && errno == EINTR) {}
    close(c->lock);
    free(c);
}
