/* GET a JSON API and read values from it. */
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

define variable oClient as class Client no-undo.
oClient = new Client().
define variable oResp as class Response no-undo.
define variable oJson as class JsonObject no-undo.

oResp = oClient:Execute(RequestBuilder:Get("https://api.frankfurter.dev/v1/latest")
                            :Query("base", "EUR"):Query("symbols", "USD,GBP"):Build()).

/* Non-2xx answers are ordinary responses: check the status yourself. */
if not oResp:IsSuccess then
do:
    message "Request failed:" oResp:StatusCode oResp:ReasonPhrase view-as alert-box.
    return.
end.

oJson = cast(oResp:AsJson(), JsonObject).
message "1 EUR =" oJson:GetJsonObject("rates"):GetDecimal("USD") "USD on" oJson:GetCharacter("date")
        skip "(body was" oResp:Body:Size "bytes; gzip decoded:" oResp:WasDecoded ")".

oClient:Close().   /* closes idle pooled connections */
