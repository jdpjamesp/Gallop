/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* Decodes an HTTP Content-Encoding (gzip, x-gzip, deflate, identity, or a comma list applied in order). */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Compression.Inflater.
using Gallop.Http.Errors.DecompressionError.

block-level on error undo, throw.

class Gallop.Http.Compression.ContentDecoder:

    /* Largest decoded body, in bytes (decompression-bomb guard). */
    define public property MaxOutput as int64 no-undo initial 536870912
        get.
        set.

    /* Verify gzip CRC-32 / zlib Adler-32 (costs time on large bodies; lengths are always checked). */
    define public property VerifyChecksum as logical no-undo initial true
        get.
        set.

    /* See Inflater:ChecksumLimit. */
    define public property ChecksumLimit as int64 no-undo initial 262144
        get.
        set.

    /* True when every coding in pcEncoding is one this decoder handles. */
    method public logical CanDecode(pcEncoding as character):
        define variable i as integer no-undo.
        define variable cCoding as character no-undo.
        if pcEncoding = ? or trim(pcEncoding) = "" then return false.
        do i = 1 to num-entries(pcEncoding):
            cCoding = lc(trim(entry(i, pcEncoding))).
            if lookup(cCoding, "gzip,x-gzip,deflate,identity") = 0 then return false.
        end.
        return true.
    end method.

    /* A new buffer with the decoded body; the codings are undone last-applied first. The caller owns it. */
    method public ByteBuffer Decode(poBody as ByteBuffer, pcEncoding as character):
        define variable oInflater as class Inflater no-undo.
        oInflater = new Inflater().
        define variable oCurrent as class ByteBuffer no-undo.
        define variable oNext as class ByteBuffer no-undo.
        define variable i as integer no-undo.
        define variable cCoding as character no-undo.

        assign oInflater:MaxOutput      = MaxOutput
               oInflater:VerifyChecksum = VerifyChecksum
               oInflater:ChecksumLimit  = ChecksumLimit.
        oCurrent = poBody.
        do on error undo, throw:
            do i = num-entries(pcEncoding) to 1 by -1:
                cCoding = lc(trim(entry(i, pcEncoding))).
                if cCoding = "identity" then next.
                if cCoding = "gzip" or cCoding = "x-gzip" then
                    oNext = oInflater:Gunzip(oCurrent).
                else if cCoding = "deflate" then
                    oNext = oInflater:Deflate(oCurrent).
                else
                    undo, throw new DecompressionError(substitute("Unsupported content coding: &1", cCoding)).
                if oCurrent <> poBody then delete object oCurrent.
                oCurrent = oNext.
            end.
            if oCurrent = poBody then
            do:
                /* only identity codings: hand back a copy so the caller always owns the result */
                oCurrent = new ByteBuffer(maximum(poBody:Size, 1)).
                oCurrent:AppendBuffer(poBody).
            end.
            return oCurrent.
            catch e as Progress.Lang.Error:
                if oCurrent <> poBody then delete object oCurrent.
                undo, throw e.
            end catch.
            finally:
                delete object oInflater.
            end finally.
        end.
    end method.

end class.
