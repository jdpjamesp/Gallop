/* gzip/deflate is transparent. Turn on the debug trace to see what happens (secrets are redacted). */
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Trace.FileTraceWriter.

define variable oClient as class Client no-undo.
define variable oResp as class Response no-undo.
define variable cLog as character no-undo.

cLog = session:temp-directory + "gallop-example-trace.log".
oClient = new Client().
oClient:Trace = new FileTraceWriter(cLog).           /* or new LogManagerTraceWriter() for the OpenEdge log */

oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/gzip"):Header("Authorization", "Bearer not-logged"):Build()).
message "decoded:" oResp:WasDecoded "| Content-Encoding on the wire:" oResp:RawHeaders:Get("Content-Encoding")
        "| Headers has it:" oResp:Headers:Has("Content-Encoding").
message "trace written to" cLog.
oClient:Close().
