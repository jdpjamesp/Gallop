/* POST a JSON body, with a header and a typed look at the answer. */
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Progress.Json.ObjectModel.JsonObject.

define variable oClient as class Client no-undo.
define variable oResp as class Response no-undo.
define variable oBody as class JsonObject no-undo.
oBody = new JsonObject().
define variable oReply as class JsonObject no-undo.

oBody:Add("title", "Hello from ABL").
oBody:Add("userId", 1).

oClient = new Client().
oResp = oClient:Execute(RequestBuilder:Post("https://jsonplaceholder.typicode.com/posts")
                            :Header("X-Request-Id", "demo-1")
                            :Json(oBody):Build()).
oReply = cast(oResp:AsJson(), JsonObject).
message oResp:StatusCode "- created post id" oReply:GetInteger("id").
oClient:Close().
