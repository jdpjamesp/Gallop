/* Default headers, Basic and Bearer auth, and a cookie jar. */
using Gallop.Http.Client.
using Gallop.Http.Cookies.CookieJar.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.

define variable oClient as class Client no-undo.
oClient = new Client().
define variable oResp as class Response no-undo.

oClient:DefaultHeaders:Add("User-Agent", "MyApp/1.0").      /* sent on every request (and redirects) */
oClient:Cookies = new CookieJar().                           /* opt in: cookies are remembered and sent back */

oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/basic-auth/me/secret"):Basic("me", "secret"):Build()).
message "basic auth:" oResp:StatusCode.

oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/bearer"):Bearer("my-token"):Build()).
message "bearer:" oResp:StatusCode.

oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/cookies/set/session/abc123"):Build()).   /* redirects, keeps the cookie */
message "after redirect:" oResp:StatusCode oResp:AsText().
oClient:Close().
