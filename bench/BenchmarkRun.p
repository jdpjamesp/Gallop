/* Compares Gallop, the stock OpenEdge.Net.HTTP client and .NET's System.Net.Http.HttpClient (via the CLR
   bridge) downloading the same bodies from tests/server/server.py (/bench/<n>[?chunk=<size>]).
   Session parameter (-param): "<sizes>;<reps>;<clients>", e.g. "1024,1048576,52428800;3;gallop,stock,dotnet".
   Prints one line per case: client, size, framing, best and median ms, MB/s, bytes received (checked). */
using Gallop.Http.Client.
using OpenEdge.Net.HTTP.IHttpClient.
using OpenEdge.Net.HTTP.IHttpRequest.
using OpenEdge.Net.HTTP.IHttpResponse.
using OpenEdge.Net.HTTP.ClientBuilder.

define variable cArg      as character no-undo.
define variable cSizes    as character no-undo initial "1024,1048576,52428800".
define variable iReps     as integer   no-undo initial 3.
define variable cClients  as character no-undo initial "gallop,stock,dotnet".
define variable cBase     as character no-undo initial "http://127.0.0.1:8765".
define variable cUrl      as character no-undo.
define variable oGallop   as Client    no-undo.
define variable oStock    as IHttpClient no-undo.
define variable oDotnet   as System.Net.Http.HttpClient no-undo.
define variable iSize     as int64     no-undo.
define variable i         as integer   no-undo.
define variable j         as integer   no-undo.
define variable k         as integer   no-undo.
define variable cClient   as character no-undo.
define variable lChunked  as logical   no-undo.
define variable aMs       as integer   no-undo extent 20.
define variable iGot      as int64     no-undo.
define variable iT0       as int64     no-undo.
define variable iBest     as integer   no-undo.
define variable iMedian   as integer   no-undo.
define variable iTmp      as integer   no-undo.
define variable cErr      as character no-undo.

cArg = session:parameter.
if num-entries(cArg, ";") >= 1 and entry(1, cArg, ";") <> "" then cSizes   = entry(1, cArg, ";").
if num-entries(cArg, ";") >= 2 then iReps    = integer(entry(2, cArg, ";")).
if num-entries(cArg, ";") >= 3 then cClients = entry(3, cArg, ";").
if os-getenv("GALLOP_TEST_SERVER") <> ? then cBase = os-getenv("GALLOP_TEST_SERVER").

oGallop = new Client().
oStock  = ClientBuilder:Build():Client.
if lookup("dotnet", cClients) > 0 then oDotnet = new System.Net.Http.HttpClient().
if valid-object(oDotnet) then oDotnet:Timeout = System.TimeSpan:FromMinutes(10).
oGallop:ReadTimeout = 0.

put unformatted substitute("&1  &2  &3  &4  &5  &6  &7", string("client", "x(8)"), string("size", "x(10)"),
                           string("framing", "x(9)"), string("best ms", "x(9)"), string("median ms", "x(10)"),
                           string("MB/s", "x(8)"), "bytes") skip.

do i = 1 to num-entries(cSizes):
    iSize = int64(entry(i, cSizes)).
    do j = 1 to 2:
        lChunked = (j = 2).
        cUrl = cBase + "/bench/" + string(iSize) + (if lChunked then "?chunk=16384" else "").
        do k = 1 to num-entries(cClients):
            cClient = entry(k, cClients).
            run MeasureCase(cClient, cUrl, iSize, output iBest, output iMedian, output iGot, output cErr).
            put unformatted
                string(cClient, "x(8)") "  " string(string(iSize), "x(10)") "  "
                string((if lChunked then "chunked" else "length"), "x(9)") "  ".
            if cErr <> "" then
                put unformatted "FAILED: " cErr skip.
            else
                put unformatted
                    string(string(iBest), "x(9)") "  " string(string(iMedian), "x(10)") "  "
                    string(string(round(iSize / 1048576 / (maximum(iMedian, 1) / 1000), 1)), "x(8)") "  "
                    (if iGot = iSize then string(iGot) else "MISMATCH " + string(iGot)) skip.
        end.
    end.
end.

if valid-object(oGallop) then oGallop:Close().

procedure MeasureCase:
    define input  parameter pcClient as character no-undo.
    define input  parameter pcUrl    as character no-undo.
    define input  parameter piSize   as int64     no-undo.
    define output parameter piBest   as integer   no-undo.
    define output parameter piMedian as integer   no-undo.
    define output parameter piGot    as int64     no-undo.
    define output parameter pcErr    as character no-undo.
    define variable r  as integer no-undo.
    define variable a  as integer no-undo extent 20.
    define variable m  as integer no-undo.
    define variable n  as integer no-undo.
    define variable t  as integer no-undo.

    pcErr = "".
    /* one warm-up (connection, JIT, class loading), then iReps timed runs */
    do r = 0 to iReps:
        iT0 = etime.
        run OneRequest(pcClient, pcUrl, output piGot).
        if r > 0 then a[r] = etime - iT0.
        if piGot <> piSize then leave.
    end.
    do m = 1 to iReps - 1:
        do n = m + 1 to iReps:
            if a[n] < a[m] then assign t = a[m] a[m] = a[n] a[n] = t.
        end.
    end.
    assign piBest   = a[1]
           piMedian = a[integer(truncate((iReps + 1) / 2, 0))].
    catch e as Progress.Lang.Error:
        pcErr = e:GetMessage(1).
    end catch.
end procedure.

procedure OneRequest:
    define input  parameter pcClient as character no-undo.
    define input  parameter pcUrl    as character no-undo.
    define output parameter piGot    as int64     no-undo.
    define variable oReq   as IHttpRequest no-undo.
    define variable oResp  as IHttpResponse no-undo.
    define variable oGResp as Gallop.Http.Response no-undo.
    define variable oMsg   as System.Net.Http.HttpResponseMessage no-undo.
    define variable oBytes as System.Array no-undo.

    case pcClient:
        when "gallop" then
        do:
            oGResp = oGallop:Execute(Gallop.Http.RequestBuilder:Get(pcUrl):Build()).
            piGot = oGResp:Body:Size.
        end.
        when "stock" then
        do:
            oReq  = OpenEdge.Net.HTTP.RequestBuilder:Get(pcUrl):Request.
            oResp = oStock:Execute(oReq).
            piGot = cast(oResp:Entity, OpenEdge.Core.ByteBucket):Size.
        end.
        when "dotnet" then
        do:
            oMsg   = oDotnet:GetAsync(pcUrl):Result.
            oBytes = oMsg:Content:ReadAsByteArrayAsync():Result.
            piGot  = oBytes:Length.
            oMsg:Dispose().
        end.
    end case.
end procedure.
