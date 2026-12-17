using Gallop.Http.Client.
using Gallop.Http.Response.
using Gallop.Http.RequestBuilder.
using Gallop.Http.ByteBuffer.
define variable oClient as Client no-undo.
define variable oResp as Response no-undo.
define variable oBuf as ByteBuffer no-undo.
define variable mData as memptr no-undo.
define variable i as integer no-undo.
define variable n as integer no-undo.
define variable cLong as character no-undo.
n = integer(session:parameter).
oClient = new Client().
set-size(mData) = 5000000.
do i = 1 to n:
    /* 30 MB real-socket body, grown buffer paths, then dropped */
    oResp = oClient:Execute(RequestBuilder:Get("http://127.0.0.1:8765/bytes/30000000"):Build()).
    oResp = ?.
    /* buffer growth + longchar conversion */
    oBuf = new ByteBuffer(16).
    oBuf:Append(mData, 1, 5000000). oBuf:Append(mData, 1, 5000000). oBuf:Append(mData, 1, 5000000).
    oBuf = ?.
    do on error undo, leave:
        oClient:Execute(RequestBuilder:Get("http://127.0.0.1:1/"):Build()).
        catch e as Progress.Lang.Error:
        end catch.
    end.
end.
set-size(mData) = 0.
message "done" n "alloc=" ByteBuffer:AllocatedBytes.
