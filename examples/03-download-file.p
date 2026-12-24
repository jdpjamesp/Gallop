/* Download a file straight to disk. */
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.

define variable oClient as class Client no-undo.
define variable oResp as class Response no-undo.
define variable cTarget as character no-undo.

cTarget = session:temp-directory + "gallop-example-download.bin".
oClient = new Client().
oClient:ReadTimeout = 60.                       /* seconds without data before TimeoutError */
oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/bytes/100000"):Build()).
if oResp:IsSuccess then
do:
    oResp:SaveToFile(cTarget).
    message "saved" oResp:Body:Size "bytes to" cTarget.
    os-delete value(cTarget).
end.
oClient:Close().
