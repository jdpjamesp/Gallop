using OpenEdge.Core.Assert.
using Gallop.Http.ByteBuffer.
using Gallop.Http.HeaderCollection.
using Gallop.Http.Response.
using Gallop.Http.Support.Bytes.
using Progress.Json.ObjectModel.JsonObject.

block-level on error undo, throw.

class Gallop.Http.ResponseTest:

    method private Response Make(piStatus as integer, pcContentType as character, pmBody as memptr):
        define variable oHeaders as HeaderCollection no-undo.
        define variable oBody    as ByteBuffer       no-undo.
        oHeaders = new HeaderCollection().
        if pcContentType <> ? then oHeaders:Set("Content-Type", pcContentType).
        oBody = new ByteBuffer().
        oBody:Append(pmBody, 1, get-size(pmBody)).
        return new Response(piStatus, "X", oHeaders, oBody).
    end method.

    @Test.
    method public void IsSuccessIs2xxOnly():
        define variable m as memptr no-undo.
        Assert:IsTrue(Make(200, ?, m):IsSuccess).
        Assert:IsTrue(Make(299, ?, m):IsSuccess).
        Assert:IsFalse(Make(301, ?, m):IsSuccess).
        Assert:IsFalse(Make(404, ?, m):IsSuccess).
    end method.

    @Test.
    method public void TextDefaultsToUtf8():
        define variable m as memptr no-undo.
        set-size(m) = 2. put-byte(m, 1) = 195. put-byte(m, 2) = 169.
        Assert:Equals(1, length(Make(200, "text/plain", m):AsText(), "CHARACTER")).
        set-size(m) = 0.
    end method.

    @Test.
    method public void TextHonoursCharsetParameter():
        define variable m as memptr no-undo.
        /* two bytes read as Latin-1 are two characters */
        set-size(m) = 2. put-byte(m, 1) = 195. put-byte(m, 2) = 169.
        Assert:Equals(2, length(Make(200, 'text/plain; charset="ISO-8859-1"', m):AsText(), "CHARACTER")).
        set-size(m) = 0.
    end method.

    @Test.
    method public void ParsesJsonBody():
        define variable m as memptr no-undo.
        define variable o as JsonObject no-undo.
        m = Bytes:Of('~{"name":"gallop","n":3~}').
        o = cast(Make(200, "application/json", m):AsJson(), JsonObject).
        set-size(m) = 0.
        Assert:Equals("gallop", o:GetCharacter("name")).
        Assert:Equals(3, o:GetInteger("n")).
    end method.

    @Test.
    method public void SavesBodyToFile():
        define variable m    as memptr    no-undo.
        define variable cTmp as character no-undo.
        define variable cIn  as longchar  no-undo.
        cTmp = session:temp-directory + "/gallop-response-test.bin".
        m = Bytes:Of("file body").
        Make(200, ?, m):SaveToFile(cTmp).
        set-size(m) = 0.
        copy-lob from file cTmp to cIn.
        os-delete value(cTmp).
        Assert:Equals("file body", string(cIn)).
    end method.

end class.
