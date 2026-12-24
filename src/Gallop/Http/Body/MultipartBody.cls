/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* multipart/form-data body made of text fields and files. Files are streamed from disk, not loaded. */
using Gallop.Http.Body.FileBody.
using Gallop.Http.Body.IBodySource.
using Gallop.Http.Body.MultipartBody.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.InvalidRequestError.

block-level on error undo, throw.

class Gallop.Http.Body.MultipartBody implements IBodySource:

    define private temp-table ttSeg no-undo
        field seq   as integer
        field segFile as logical
        field segBuf as Progress.Lang.Object
        field segPath as character
        field segSize as int64
        index idx is primary unique seq.

    define private variable iNext as integer no-undo initial 1.
    define private variable iCur as integer no-undo initial 1.
    define private variable iOffset as int64 no-undo.
    define private variable lSealed as logical no-undo.
    define private variable cCrLf as character no-undo.

    define public property Boundary as character no-undo get. private set.
    define private variable iLength as int64 no-undo.
    /* Reading the length seals the body (adds the closing boundary), so it is always the exact size sent. */
    define public property ContentLength as int64 no-undo
        get():
            Seal().
            return iLength.
        end get.
    define public property ContentType as character no-undo get. private set.

    constructor public MultipartBody():
        cCrLf = chr(13) + chr(10).
        Boundary = "----GallopBoundary" + guid(generate-uuid).
        ContentType = "multipart/form-data; boundary=" + Boundary.
    end constructor.

    destructor public MultipartBody():
        for each ttSeg:
            if valid-object(ttSeg.segBuf) then delete object ttSeg.segBuf.
            delete ttSeg.
        end.
    end destructor.

    method private character Checked(pcValue as character):
        if index(pcValue, chr(13)) > 0 or index(pcValue, chr(10)) > 0 or index(pcValue, '"') > 0 then
            undo, throw new InvalidRequestError("Multipart field and file names must not contain quotes or line breaks").
        return pcValue.
    end method.

    method private void AddText(pcText as character):
        define variable oBuf as class ByteBuffer no-undo.
        oBuf = new ByteBuffer().
        oBuf:AppendLongchar(pcText, "utf-8").
        create ttSeg.
        assign ttSeg.seq = iNext  ttSeg.segBuf = oBuf  ttSeg.segSize = oBuf:Size  iNext = iNext + 1
               iLength = iLength + oBuf:Size.
    end method.

    method private void NotSealed():
        if lSealed then undo, throw new InvalidRequestError("Multipart body can no longer be changed once it has been read").
    end method.

    method public MultipartBody AddField(pcName as character, pcValue as character):
        NotSealed().
        AddText("--" + Boundary + cCrLf + 'Content-Disposition: form-data; name="' + Checked(pcName) + '"'
                + cCrLf + cCrLf + (if pcValue = ? then "" else pcValue) + cCrLf).
        return this-object.
    end method.

    method public MultipartBody AddFile(pcName as character, pcPath as character):
        return AddFile(pcName, pcPath, "application/octet-stream").
    end method.

    method public MultipartBody AddFile(pcName as character, pcPath as character, pcContentType as character):
        define variable cFull as character no-undo.
        define variable cLeaf as character no-undo.
        NotSealed().
        Gallop.Http.Body.FileBody:Locate(pcPath).
        if file-info:full-pathname = ? or index(file-info:file-type, "F") = 0 then
            undo, throw new InvalidRequestError(substitute("Upload file not found: &1", pcPath)).
        cFull = file-info:full-pathname.
        cLeaf = replace(cFull, "~\", "/").
        cLeaf = entry(num-entries(cLeaf, "/"), cLeaf, "/").
        AddText("--" + Boundary + cCrLf + 'Content-Disposition: form-data; name="' + Checked(pcName)
                + '"; filename="' + Checked(cLeaf) + '"' + cCrLf
                + "Content-Type: " + (if pcContentType = ? or pcContentType = "" then "application/octet-stream" else pcContentType)
                + cCrLf + cCrLf).
        create ttSeg.
        assign ttSeg.seq = iNext  ttSeg.segFile = true  ttSeg.segPath = cFull  ttSeg.segSize = file-info:file-size
               iNext = iNext + 1
               iLength = iLength + file-info:file-size.
        AddText(cCrLf).
        return this-object.
    end method.

    method private void Seal():
        if lSealed then return.
        AddText("--" + Boundary + "--" + cCrLf).
        lSealed = true.
    end method.

    method public void Reset():
        Seal().
        iCur = 1.
        iOffset = 0.
    end method.

    method public int64 ReadChunk(poOut as ByteBuffer, piMax as int64):
        define variable iTotal as int64 no-undo.
        define variable iTake as int64 no-undo.
        define variable mTmp as memptr no-undo.
        Seal().
        do on error undo, throw:
            do while iTotal < piMax:
                find first ttSeg where ttSeg.seq = iCur no-error.
                if not available ttSeg then leave.
                iTake = minimum(piMax - iTotal, ttSeg.segSize - iOffset).
                if iTake > 0 then
                do:
                    if ttSeg.segFile then
                    do:
                        set-size(mTmp) = iTake.
                        copy-lob from file ttSeg.segPath starting at iOffset + 1 for iTake to mTmp no-convert.
                        poOut:Append(mTmp, 1, iTake).
                        set-size(mTmp) = 0.
                    end.
                    else
                        poOut:AppendSlice(cast(ttSeg.segBuf, ByteBuffer), iOffset + 1, iTake).
                    assign iOffset = iOffset + iTake  iTotal = iTotal + iTake.
                end.
                if iOffset >= ttSeg.segSize then assign iCur = iCur + 1  iOffset = 0.
            end.
            finally:
                set-size(mTmp) = 0.
            end finally.
        end.
        return iTotal.
    end method.

end class.
