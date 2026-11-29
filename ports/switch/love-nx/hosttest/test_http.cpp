// Host test for the love-nx HTTPS request bridge (../0001-gen1recomp-https-bridge.patch).
//
// Compiles the patched Http.cpp for Linux against curl 7.69.1 (the version
// devkitPro ships for Switch) and runs it against real HTTPS endpoints. It
// covers the request logic (methods, headers, bodies, redirects, envelope,
// limits). It does NOT cover the Switch's TLS: devkitPro's curl uses the
// console's ssl service and its built-in CA list, which only real hardware
// has, so this host build uses mbedtls with Debian's CA store.
// Needs the network, so it is a manual check, not a CI suite.
// Run: ports/switch/love-nx/hosttest/run.sh
#include "Http.h"
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>
using namespace love::system::nx;
static int fails = 0;
static std::string head(const std::string &env) { return env.substr(0, env.find('\n')); }
static std::string body(const std::string &env) { size_t p = env.find('\n'); return p == std::string::npos ? "" : env.substr(p + 1); }
static void expect(bool ok, const char *what, const std::string &got) {
  printf("%s  %s  [%s]\n", ok ? "PASS" : "FAIL", what, got.substr(0, 120).c_str());
  if (!ok) fails++;
}
static std::string req(const char *url, const char *method = "GET", std::vector<std::string> h = {}, const char *b = nullptr) {
  std::string out; httpRequest(url, method, h, b, b ? strlen(b) : 0, "gen1recomp-hosttest", out); return out;
}
int main() {
  std::string r;
  r = req("https://example.com/"); expect(head(r) == "STATUS 200", "GET example.com", head(r));
  r = req("https://sync.147.182.215.255.sslip.io/"); expect(head(r).rfind("STATUS ", 0) == 0, "sync server TLS chain (ISRG Root X2 / Root YE) verifies", head(r));
  r = req("http://example.com/"); expect(head(r) == "ERROR https only", "plain http refused", head(r));
  r = req("https://expired.badssl.com/"); expect(head(r).rfind("ERROR", 0) == 0, "expired cert refused", head(r));
  r = req("https://self-signed.badssl.com/"); expect(head(r).rfind("ERROR", 0) == 0, "self-signed cert refused", head(r));
  r = req("https://wrong.host.badssl.com/"); expect(head(r).rfind("ERROR", 0) == 0, "wrong host refused", head(r));
  r = req("https://untrusted-root.badssl.com/"); expect(head(r).rfind("ERROR", 0) == 0, "untrusted root refused", head(r));
  r = req("https://httpbin.org/redirect-to?url=https%3A%2F%2Fexample.com%2F&status_code=302"); expect(head(r) == "STATUS 200", "https redirect followed", head(r));
  r = req("https://httpbin.org/redirect-to?url=http%3A%2F%2Fexample.com%2F&status_code=302"); expect(head(r).rfind("ERROR", 0) == 0, "redirect to http refused", head(r));
  r = req("https://httpbin.org/redirect/7"); expect(head(r) == "ERROR too many redirects", "redirect loop capped", head(r));
  r = req("https://httpbin.org/anything", "PUT", {"x-sync-token", "abc123", "Content-Type", "application/json"}, "{\"blob\":\"return {}\"}");
  expect(head(r) == "STATUS 200", "PUT goes out", head(r));
  std::string b = body(r);
  expect(b.find("\"method\": \"PUT\"") != std::string::npos, "method is PUT", b);
  expect(b.find("\"X-Sync-Token\": \"abc123\"") != std::string::npos, "token header sent", b);
  expect(b.find("{\\\"blob\\\":\\\"return {}\\\"}") != std::string::npos, "body sent byte-for-byte", b);
  expect(b.find("gen1recomp-hosttest") != std::string::npos, "user agent sent", b);
  expect(b.find("Expect") == std::string::npos, "no Expect: 100-continue", b);
  r = req("https://httpbin.org/anything", "DELETE", {"x-sync-token", "abc"}); expect(head(r) == "STATUS 200" && body(r).find("\"method\": \"DELETE\"") != std::string::npos, "DELETE goes out", head(r));
  r = req("https://httpbin.org/status/409"); expect(head(r) == "STATUS 409", "4xx comes back as STATUS", head(r));
  r = req("https://httpbin.org/redirect-to?url=%2Fanything&status_code=307", "PUT", {}, "kept"); expect(head(r) == "STATUS 200" && body(r).find("\"method\": \"PUT\"") != std::string::npos && body(r).find("kept") != std::string::npos, "307 keeps PUT + body", head(r));
  r = req("https://httpbin.org/redirect-to?url=%2Fanything&status_code=302", "POST", {}, "kept"); expect(head(r) == "STATUS 200" && body(r).find("\"method\": \"POST\"") != std::string::npos && body(r).find("kept") != std::string::npos, "302 keeps POST + body (like Android)", head(r));
  r = req("https://speed.cloudflare.com/__down?bytes=5000000"); expect(head(r) == "ERROR the reply was too large", "5 MB reply refused", head(r));
  r = req("https://example.com/", "PATCH"); expect(head(r) == "ERROR unsupported request method", "PATCH refused", head(r));
  r = req("https://example.com/", "GET", {"x-evil", "a\r\nInjected: 1"}); expect(head(r) == "ERROR bad request header", "CRLF in value refused", head(r));
  r = req("https://example.com/", "GET", {"x-a"}); expect(head(r) == "ERROR bad request header", "odd header list refused", head(r));
  r = req("https://example.com/", "GET", {"Host: evil.com", "x"}); expect(head(r) == "ERROR bad request header", "colon in name refused", head(r));
  r = req("https://no-such-host.invalid/"); expect(head(r).rfind("ERROR", 0) == 0, "DNS failure is ERROR", head(r));
  r = req("https://example.com/", "GET", {"x-a", std::string("ok\0Injected: 1", 14)}); expect(head(r) == "ERROR bad request header", "NUL in value refused", head(r));
  { std::string out; httpRequest("https://example.com/", "GET", {}, nullptr, 0, "ua\r\nX-Evil: 1", out);
    expect(head(out) == "ERROR bad request header", "CRLF in user agent refused", head(out)); }
  printf("\n%d failed\n", fails);
  return fails ? 1 : 0;
}
