#ifndef BLACK_TRANSPORT_H
#define BLACK_TRANSPORT_H
#include <errno.h>
#include <stdint.h>
#include <sys/socket.h>
#include <unistd.h>
#include "wire.h"

/* A private socketpair, never a listening socket. Losing one peer must
 * return an error to the other, not terminate LÖVE with SIGPIPE. */
static inline void black_socket(int fd)
{
#ifdef SO_NOSIGPIPE
    int on = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
#else
    (void)fd;
#endif
}

static inline int black_write(int fd, const void *buf, size_t count)
{
    const char *p = buf;
    while (count) {
        ssize_t n = send(fd, p, count,
#ifdef MSG_NOSIGNAL
            MSG_NOSIGNAL
#else
            0
#endif
        );
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return -1;
        p += n;
        count -= (size_t)n;
    }
    return 0;
}
#endif
