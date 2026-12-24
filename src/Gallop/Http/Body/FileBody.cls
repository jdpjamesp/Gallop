/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Streams a file from disk in chunks; the file is never held in memory whole and no handle stays open. */
using Gallop.Http.Body.IBodySource.
using Gallop.Http.ByteBuffer.
using Gallop.Http.Errors.InvalidRequestError.

block-level on error undo, throw.

class Gallop.Http.Body.FileBody implements IBodySource:

    define private variable cPath as character no-undo.
    define private variable iPos as int64 no-undo.

    define public property ContentLength as int64 no-undo get. private set.
    define public property ContentType as character no-undo initial "application/octet-stream" get. set.

    /* Resolves an upload path and leaves FILE-INFO pointing at it. A relative path means relative to the working
       directory: on Linux a bare name such as "data.json" would otherwise be searched on the PROPATH only. */
    method public static character Locate(pcPath as character):
        if pcPath <> ? and pcPath <> "" and not (pcPath begins "/" or pcPath begins "~\" or pcPath begins "./"
                                                 or pcPath begins "../" or pcPath begins ".~\" or substring(pcPath, 2, 1) = ":") then
        do:
            file-info:file-name = "./" + pcPath.
            if file-info:full-pathname <> ? then return file-info:full-pathname.
        end.
        file-info:file-name = pcPath.
        return file-info:full-pathname.
    end method.

    constructor public FileBody(pcPath as character):
        Locate(pcPath).
        if file-info:full-pathname = ? or index(file-info:file-type, "F") = 0 then
            undo, throw new InvalidRequestError(substitute("Upload file not found: &1", pcPath)).
        cPath = file-info:full-pathname.
        ContentLength = file-info:file-size.
    end constructor.

    constructor public FileBody(pcPath as character, pcContentType as character):
        this-object(pcPath).
        ContentType = pcContentType.
    end constructor.

    method public void Reset():
        iPos = 0.
    end method.

    method public int64 ReadChunk(poOut as ByteBuffer, piMax as int64):
        define variable mTmp as memptr no-undo.
        define variable iLen as int64 no-undo.
        iLen = minimum(piMax, ContentLength - iPos).
        if iLen <= 0 then return 0.
        do on error undo, throw:
            set-size(mTmp) = iLen.
            copy-lob from file cPath starting at iPos + 1 for iLen to mTmp no-convert.
            poOut:Append(mTmp, 1, iLen).
            iPos = iPos + iLen.
            finally:
                set-size(mTmp) = 0.
            end finally.
        end.
        return iLen.
    end method.

end class.
