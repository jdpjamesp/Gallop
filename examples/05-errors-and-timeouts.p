/* Typed errors: catch exactly what you care about. HTTP error statuses (404, 500...) are NOT errors. */
using Gallop.Http.Client.
using Gallop.Http.RequestBuilder.
using Gallop.Http.Response.
using Gallop.Http.Errors.ConnectError.
using Gallop.Http.Errors.DecompressionError.
using Gallop.Http.Errors.TimeoutError.
using Gallop.Http.Errors.TlsError.

define variable oClient as class Client no-undo.
oClient = new Client().
define variable oResp as class Response no-undo.

oClient:ConnectTimeout = 5000.      /* ms, includes the TLS handshake */
oClient:ReadTimeout    = 3.         /* seconds of silence */
oClient:TotalTimeout   = 10.        /* whole call, redirects included */

do on error undo, leave:
    oResp = oClient:Execute(RequestBuilder:Get("https://httpbin.org/delay/8"):Build()).
    message "status" oResp:StatusCode.
    catch eT as TimeoutError:
        message "too slow:" eT:GetMessage(1).
    end catch.
    catch eTls as TlsError:                       /* untrusted / expired / wrong host / protocol (see docs/TLS.md) */
        message "TLS problem:" eTls:GetMessage(1).
    end catch.
    catch eC as ConnectError:                     /* refused, unreachable, DNS, timed out connecting */
        message "cannot connect:" eC:GetMessage(1).
    end catch.
    catch eD as DecompressionError:               /* corrupt gzip/deflate, or over MaxDecodedSize */
        message "bad compressed data:" eD:GetMessage(1).
    end catch.
end.
oClient:Close().
