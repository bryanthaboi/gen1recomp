// Manual host test for the love-nx HTTPS bridge. Run: ports/switch/love-nx/hosttest/run.sh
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
  for (int i = 0; i < 3 && head(r) != "STATUS 200"; i++) r = req("https://httpbin.org/get");
  if (head(r) != "STATUS 200") {
    printf("httpbin.org is not answering (%s), so most checks cannot run. Try again later.\n", head(r).c_str());
    return 2;
  }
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
  bool dl = httpDownload("https://example.com/", "/tmp/g1r-dl.html", "gen1recomp-hosttest", "text/html");
  FILE *f = fopen("/tmp/g1r-dl.html", "rb"); expect(dl && f != nullptr, "httpDownload writes the file", dl ? "true" : "false"); if (f) fclose(f);
  FILE *p = fopen("/tmp/g1r-dl.html.part", "rb"); expect(p == nullptr, "no .part left behind", ""); if (p) fclose(p);
  dl = httpDownload("https://github.com/bryanthaboi/gen1recomp-mod-index/archive/refs/heads/main.zip", "/tmp/g1r-index.zip", "gen1recomp-mod-index", nullptr);
  expect(dl, "httpDownload follows GitHub's redirect to its download host", dl ? "true" : "false");
  f = fopen("/tmp/g1r-keep.txt", "wb"); if (f) { fputs("good", f); fclose(f); }
  dl = httpDownload("https://httpbin.org/status/404", "/tmp/g1r-keep.txt", nullptr, nullptr); expect(!dl, "httpDownload 404 is false", dl ? "true" : "false");
  char keep[8] = {0}; f = fopen("/tmp/g1r-keep.txt", "rb"); if (f) { fread(keep, 1, 4, f); fclose(f); }
  expect(std::string(keep) == "good", "a failed download leaves the old file alone", keep);
  dl = httpDownload("http://example.com/", "/tmp/g1r-http.html", nullptr, nullptr); expect(!dl, "httpDownload refuses plain http", dl ? "true" : "false");
  dl = httpDownload("https://expired.badssl.com/", "/tmp/g1r-bad.html", nullptr, nullptr); expect(!dl, "httpDownload refuses a bad cert", dl ? "true" : "false");
  bool posted = httpPost("https://httpbin.org/post", "log line\n", 9, "text/plain", nullptr); expect(posted, "httpPost 2xx is true", posted ? "true" : "false");
  posted = httpPost("https://httpbin.org/status/500", "x", 1, nullptr, nullptr); expect(!posted, "httpPost 500 is false", posted ? "true" : "false");
  posted = httpPost("https://httpbin.org/post", "x", 1, "text/plain\r\nX-Evil: 1", nullptr); expect(!posted, "httpPost refuses CRLF in content type", posted ? "true" : "false");
  posted = httpPost("https://httpbin.org/post", "x", 1, nullptr, "ua\r\nX-Evil: 1"); expect(!posted, "httpPost refuses CRLF in user agent", posted ? "true" : "false");
  dl = httpDownload("https://example.com/", "/tmp/g1r-ua.html", "ua\r\nX-Evil: 1", nullptr); expect(!dl, "httpDownload refuses CRLF in user agent", dl ? "true" : "false");
  dl = httpDownload("https://example.com/", "/tmp/g1r-acc.html", nullptr, "text/html\r\nX-Evil: 1"); expect(!dl, "httpDownload refuses CRLF in accept", dl ? "true" : "false");

  printf("\n%d failed\n", fails);
  return fails ? 1 : 0;
}
