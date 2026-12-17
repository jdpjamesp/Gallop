/* Calls real public APIs through Gallop and prints PASS/FAIL per check. Free services, no keys, no personal
   data sent (generic User-Agent only). Be polite: few requests, and the transport.rest endpoint is rate limited. */
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonArray.
using Progress.Json.ObjectModel.JsonObject.

define variable oClient as Client no-undo.
define variable oResp   as Response no-undo.
define variable iT0     as int64 no-undo.
define variable cName   as character no-undo.
define variable cDetail as character no-undo.
define variable lOk     as logical no-undo.
define variable iPass   as integer no-undo.
define variable iFail   as integer no-undo.
define variable cNames  as character extent no-undo.
define variable iDays   as integer no-undo.
define variable cDbId   as character no-undo.
define variable cDbKey  as character no-undo.
define variable cEva    as character no-undo initial ?.
define variable lcXml   as longchar no-undo.
define variable hDoc    as handle no-undo.
define variable hRoot   as handle no-undo.
define variable hNode   as handle no-undo.
define variable iChild  as integer no-undo.
define variable iStops  as integer no-undo.
define variable dtNow   as datetime no-undo.

oClient = new Client().
oClient:DefaultHeaders:Add("User-Agent", "Gallop-live-smoke/0.1").
oClient:DefaultHeaders:Add("Accept", "application/json").
oClient:ReadTimeout = 30.
oClient:TotalTimeout = 60.

procedure Report:
    define input parameter pcName as character no-undo.
    define input parameter plOk as logical no-undo.
    define input parameter pcDetail as character no-undo.
    if plOk then iPass = iPass + 1. else iFail = iFail + 1.
    put unformatted (if plOk then "PASS " else "FAIL ") string(pcName, "x(34)") " " string(etime - iT0) "ms  " pcDetail skip.
end procedure.

/* ---------- Frankfurter: foreign exchange (HTTPS, JSON, gzip negotiated) ---------- */
cName = "frankfurter latest EUR->USD,GBP,JPY".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://api.frankfurter.dev/v1/latest?base=EUR&symbols=USD,GBP,JPY"):Build()).
    define variable oJ as JsonObject no-undo.
    oJ = cast(oResp:AsJson(), JsonObject).
    lOk = oResp:StatusCode = 200 and oJ:GetJsonObject("rates"):Has("USD").
    cDetail = substitute("status &1 decoded=&2 enc=&3 USD=&4", oResp:StatusCode, oResp:WasDecoded,
                         oResp:RawHeaders:Get("Content-Encoding"), string(oJ:GetJsonObject("rates"):GetDecimal("USD"))).
    catch e as Progress.Lang.Error:
        lOk = false. cDetail = e:GetClass():TypeName + ": " + e:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

cName = "frankfurter time series (bigger body)".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://api.frankfurter.dev/v1/2024-01-01..2024-12-31?base=EUR&symbols=USD,GBP,JPY,CHF"):Build()).
    oJ = cast(oResp:AsJson(), JsonObject).
    cNames = oJ:GetJsonObject("rates"):GetNames().
    iDays = extent(cNames).
    lOk = oResp:StatusCode = 200 and iDays > 200.
    cDetail = substitute("status &1 days=&2 bytes=&3 decoded=&4", oResp:StatusCode, iDays,
                         oResp:Body:Size, oResp:WasDecoded).
    catch e2 as Progress.Lang.Error:
        lOk = false. cDetail = e2:GetClass():TypeName + ": " + e2:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

/* ---------- German public transport via the community transport.rest HAFAS API (BVG Berlin; the db.* host no longer resolves and the vbb.* host was timing out) ---------- */
cName = "BVG station search (Alexanderplatz)".
iT0 = etime.
define variable oArr as JsonArray no-undo.
define variable cId as character no-undo.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://v6.bvg.transport.rest/locations"):Query("query", "Alexanderplatz"):Query("results", "1"):Build()).
    if oResp:StatusCode <> 200 then undo, throw new Progress.Lang.AppError(substitute("HTTP &1", oResp:StatusCode), 0).
    oArr = cast(oResp:AsJson(), JsonArray).
    cId = oArr:GetJsonObject(1):GetCharacter("id").
    lOk = oResp:StatusCode = 200 and oArr:Length = 1.
    cDetail = substitute("status &1 id=&2 name=&3", oResp:StatusCode, cId, oArr:GetJsonObject(1):GetCharacter("name")).
    catch e3 as Progress.Lang.Error:
        lOk = false. cDetail = e3:GetClass():TypeName + ": " + e3:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

if cId <> ? and cId <> "" then
do:
    cName = "BVG departures for that station".
    iT0 = etime.
    do on error undo, leave:
        oResp = oClient:Execute(RequestBuilder:Get("https://v6.bvg.transport.rest/stops/" + cId + "/departures"):Query("duration", "30"):Query("results", "5"):Build()).
        if oResp:StatusCode <> 200 then undo, throw new Progress.Lang.AppError(substitute("HTTP &1", oResp:StatusCode), 0).
        oJ = cast(oResp:AsJson(), JsonObject).
        lOk = oResp:StatusCode = 200 and oJ:Has("departures").
        cDetail = substitute("status &1 departures=&2", oResp:StatusCode, oJ:GetJsonArray("departures"):Length).
        catch e4 as Progress.Lang.Error:
            lOk = false. cDetail = e4:GetClass():TypeName + ": " + e4:GetMessage(1).
        end catch.
    end.
    run Report(cName, lOk, cDetail).
end.

/* ---------- Transitous (open Europe-wide router; includes Deutsche Bahn services) ---------- */
cName = "Transitous geocode 'Berlin Hbf'".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://api.transitous.org/api/v1/geocode"):Query("text", "Berlin Hbf"):Build()).
    if oResp:StatusCode <> 200 then undo, throw new Progress.Lang.AppError(substitute("HTTP &1", oResp:StatusCode), 0).
    oArr = cast(oResp:AsJson(), JsonArray).
    lOk = oArr:Length > 0.
    cDetail = substitute("status &1 matches=&2 first=&3 (&4 bytes, decoded=&5)", oResp:StatusCode, oArr:Length,
                         oArr:GetJsonObject(1):GetCharacter("name"), oResp:Body:Size, oResp:WasDecoded).
    catch e11 as Progress.Lang.Error:
        lOk = false. cDetail = e11:GetClass():TypeName + ": " + e11:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

/* ---------- Deutsche Bahn official API Marketplace: StaDa station data (needs your own free key) ----------
   Subscribe your application to "StaDa - Station Data", then set GALLOP_DB_CLIENT_ID and GALLOP_DB_API_KEY in the
   environment (never commit them). The key is sent only to apis.deutschebahn.com and is never printed. */
cDbId  = os-getenv("GALLOP_DB_CLIENT_ID").
cDbKey = os-getenv("GALLOP_DB_API_KEY").
if cDbId = ? or cDbId = "" or cDbKey = ? or cDbKey = "" then
    put unformatted "SKIP DB StaDa (set GALLOP_DB_CLIENT_ID and GALLOP_DB_API_KEY to run)" skip.
else
do:
    cName = "DB StaDa station search 'Berlin Haupt*'".
    iT0 = etime.
    do on error undo, leave:
        oResp = oClient:Execute(RequestBuilder:Get("https://apis.deutschebahn.com/db-api-marketplace/apis/station-data/v2/stations")
                                    :Query("searchstring", "Berlin Haupt*"):Query("limit", "5")
                                    :Header("DB-Client-Id", cDbId):Header("DB-Api-Key", cDbKey):Build()).
        if oResp:StatusCode <> 200 then
            undo, throw new Progress.Lang.AppError(substitute("HTTP &1 &2 (subscribed to StaDa? valid key?) &3", oResp:StatusCode, oResp:ReasonPhrase, substring(oResp:AsText(), 1, 300)), 0).
        oJ = cast(oResp:AsJson(), JsonObject).
        oArr = oJ:GetJsonArray("result").
        lOk = oArr:Length > 0.
        cDetail = substitute("status &1 total=&2 first=&3 (eva &4) bytes=&5 decoded=&6", oResp:StatusCode, oJ:GetInteger("total"),
                             oArr:GetJsonObject(1):GetCharacter("name"), oArr:GetJsonObject(1):GetJsonArray("evaNumbers"):GetJsonObject(1):GetInt64("number"),
                             oResp:Body:Size, oResp:WasDecoded).
        catch e12 as Progress.Lang.Error:
            lOk = false. cDetail = e12:GetClass():TypeName + ": " + e12:GetMessage(1).
        end catch.
    end.
    run Report(cName, lOk, cDetail).
end.

/* ---------- general behaviour against httpbin-style endpoints ---------- */
cName = "httpbin gzip".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/gzip"):Build()).
    oJ = cast(oResp:AsJson(), JsonObject).
    lOk = oResp:StatusCode = 200 and oJ:GetLogical("gzipped").
    cDetail = substitute("status &1 decoded=&2", oResp:StatusCode, oResp:WasDecoded).
    catch e5 as Progress.Lang.Error:
        lOk = false. cDetail = e5:GetClass():TypeName + ": " + e5:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

cName = "httpbin deflate".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/deflate"):Build()).
    oJ = cast(oResp:AsJson(), JsonObject).
    lOk = oResp:StatusCode = 200 and oJ:GetLogical("deflated").
    cDetail = substitute("status &1 decoded=&2", oResp:StatusCode, oResp:WasDecoded).
    catch e6 as Progress.Lang.Error:
        lOk = false. cDetail = e6:GetClass():TypeName + ": " + e6:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

cName = "httpbin 3 redirects (https)".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/redirect/3"):Build()).
    lOk = oResp:StatusCode = 200 and oResp:Url:PathAndQuery = "/get".
    cDetail = substitute("status &1 final=&2", oResp:StatusCode, oResp:Url:PathAndQuery).
    catch e7 as Progress.Lang.Error:
        lOk = false. cDetail = e7:GetClass():TypeName + ": " + e7:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

cName = "httpbin 404 is a response not an error".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/status/404"):Build()).
    lOk = oResp:StatusCode = 404.
    cDetail = substitute("status &1", oResp:StatusCode).
    catch e8 as Progress.Lang.Error:
        lOk = false. cDetail = e8:GetClass():TypeName + ": " + e8:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

cName = "jsonplaceholder POST json".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Post("https://jsonplaceholder.typicode.com/posts"):Body('~{"title":"gallop","body":"hi","userId":1~}', "application/json"):Build()).
    oJ = cast(oResp:AsJson(), JsonObject).
    lOk = oResp:StatusCode = 201 and oJ:GetCharacter("title") = "gallop".
    cDetail = substitute("status &1 id=&2", oResp:StatusCode, oJ:GetInteger("id")).
    catch e9 as Progress.Lang.Error:
        lOk = false. cDetail = e9:GetClass():TypeName + ": " + e9:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

cName = "example.com plain http".
iT0 = etime.
do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("http://example.com/"):Build()).
    lOk = oResp:StatusCode = 200 and index(oResp:AsText(), "Example Domain") > 0.
    cDetail = substitute("status &1 bytes=&2", oResp:StatusCode, oResp:Body:Size).
    catch e10 as Progress.Lang.Error:
        lOk = false. cDetail = e10:GetClass():TypeName + ": " + e10:GetMessage(1).
    end catch.
end.
run Report(cName, lOk, cDetail).

oClient:Close().
put unformatted skip substitute("&1 passed, &2 failed", iPass, iFail) skip.
