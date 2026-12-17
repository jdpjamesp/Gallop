/* Pure-ABL inflate (RFC 1951) with gzip (RFC 1952) and zlib (RFC 1950) framing.

   Speed design (ABL has no bit operators and every statement costs about 0.3 us):
   - input is copied once into a MEMPTR; bits are read 8 bytes at a time with get-int64 and cut out with
     get-bits, so there is no per-bit loop and no bit buffer to shift;
   - literal/length and distance codes of up to 10 bits are decoded with one table lookup (longer, rare codes
     fall back to canonical decoding);
   - output goes into a 256 KB work buffer that also holds the 32 KB history window; matches are copied
     with put-bytes/get-bytes (doubling for overlapping runs) and the buffer is appended to the result in bulk;
   - checksums run over the flushed output in bulk (they can be switched off with VerifyChecksum).
   Output is capped by MaxOutput (decompression-bomb guard). Corrupt, truncated or mismatching input raises
   DecompressionError; exceeding the cap raises DecodedSizeLimitError. */
using Gallop.Http.ByteBuffer.
using Gallop.Http.Compression.Crc32.
using Gallop.Http.Errors.DecodedSizeLimitError.
using Gallop.Http.Errors.DecompressionError.

block-level on error undo, throw.

class Gallop.Http.Compression.Inflater:

    &scoped-define window    32768
    &scoped-define out-size  294912     /* window + 256 KB of fresh output */
    &scoped-define fast-bits 10

    /* Most bytes the decoded result may have. */
    define public property MaxOutput as int64 no-undo initial 536870912
        get.
        set.

    /* Verify the gzip CRC-32 / zlib Adler-32. The gzip ISIZE is always checked. */
    define public property VerifyChecksum as logical no-undo initial true
        get.
        set.

    /* Checksums are only verified when the compressed input is at most this many bytes. ABL has no XOR, so
       checking costs about 1 us per decoded byte (CRC-32) or 0.4 us (Adler-32) against ~0.1 us to inflate:
       on big downloads it would dominate. Larger inputs still get full structural validation (every Huffman
       code, distance and block is checked) and the gzip length check. Use a huge value to always verify. */
    define public property ChecksumLimit as int64 no-undo initial 262144
        get.
        set.

    define private variable mIn        as memptr    no-undo.
    define private variable mOut       as memptr    no-undo.
    define private variable iInLen     as int64     no-undo.
    define private variable oOut       as ByteBuffer no-undo.
    define private variable iPos       as int64     no-undo.   /* next unread input byte (1-based) */
    define private variable iOff       as integer   no-undo.   /* bits already used in that byte, 0-7 */
    define private variable iOut       as int64     no-undo.   /* next free index in mOut */
    define private variable iFlushNext as int64     no-undo.   /* first index of mOut not yet appended to oOut */
    define private variable iMember    as int64     no-undo.   /* bytes flushed for the current member */
    define private variable iCrc       as int64     no-undo.
    define private variable iAdlerA    as int64     no-undo.
    define private variable iAdlerB    as int64     no-undo.
    define private variable lCrc       as logical   no-undo.
    define private variable lAdler     as logical   no-undo.
    define private variable lVerify    as logical   no-undo.   /* VerifyChecksum, within ChecksumLimit */

    define private variable aLenBase  as integer extent 29 no-undo.
    define private variable aLenExtra as integer extent 29 no-undo.
    define private variable aDstBase  as integer extent 30 no-undo.
    define private variable aDstExtra as integer extent 30 no-undo.
    define private variable aClOrder  as integer extent 19 no-undo.
    define private variable aByte     as integer extent 64 no-undo.   /* aByte[n + 1] = n div 8 */
    define private variable aBit      as integer extent 64 no-undo.   /* aBit[n + 1]  = n mod 8 */
    define private variable aPow2     as integer extent 16 no-undo.   /* aPow2[n + 1] = 2^n */
    define private variable aLens     as integer extent 340 no-undo.  /* code lengths: lit/len+dist, then code-length code at 321 */
    define private variable aCnt      as integer extent 48 no-undo.    /* per set: codes of each length 0..15 */
    define private variable aSorted   as integer extent 960 no-undo.   /* per set (320 each): symbols in canonical order */
    define private variable aFastSym  as integer extent 2048 no-undo.  /* set 0 at 1..1024, set 1 at 1025..2048 */
    define private variable aFastLen  as integer extent 2048 no-undo.

    constructor public Inflater():
        define variable i as integer no-undo.
        do i = 1 to 29:
            assign aLenBase[i]  = integer(entry(i, "3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258"))
                   aLenExtra[i] = integer(entry(i, "0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0")).
        end.
        do i = 1 to 30:
            assign aDstBase[i]  = integer(entry(i, "1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577"))
                   aDstExtra[i] = integer(entry(i, "0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13")).
        end.
        do i = 1 to 19:
            aClOrder[i] = integer(entry(i, "16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15")).
        end.
        do i = 0 to 63:
            assign aByte[i + 1] = truncate(i / 8, 0)
                   aBit[i + 1]  = i mod 8.
        end.
        aPow2[1] = 1.
        do i = 2 to 16:
            aPow2[i] = aPow2[i - 1] * 2.
        end.
    end constructor.

    destructor public Inflater():
        FreeWork().
    end destructor.

    /* ---------------------------------------------------------------- public API (each returns a new buffer) */

    /* gzip, possibly several members back to back. */
    method public ByteBuffer Gunzip(poIn as ByteBuffer):
        return InflateAs(poIn, "gzip").
    end method.

    /* zlib-wrapped deflate. */
    method public ByteBuffer Zlib(poIn as ByteBuffer):
        return InflateAs(poIn, "zlib").
    end method.

    /* A bare deflate stream. */
    method public ByteBuffer Raw(poIn as ByteBuffer):
        return InflateAs(poIn, "raw").
    end method.

    /* HTTP "deflate": zlib-wrapped as the RFC says, but raw deflate is tolerated (some servers send it). */
    method public ByteBuffer Deflate(poIn as ByteBuffer):
        return InflateAs(poIn, "deflate").
    end method.

    /* ---------------------------------------------------------------- framing */

    method private ByteBuffer InflateAs(poIn as ByteBuffer, pcKind as character):
        define variable iInit as int64 no-undo.
        define variable iHint as int64 no-undo.
        if poIn:Size = 0 then
            undo, throw new DecompressionError("No data to decompress").
        iInit = minimum(MaxOutput, poIn:Size * (if pcKind = "gzip" then 16 else 4) + 65536).
        lVerify = VerifyChecksum and poIn:Size <= ChecksumLimit.
        oOut = new ByteBuffer(iInit).
        do on error undo, throw:
            AllocateWork(poIn).
            if pcKind = "gzip" then
            do:
                /* ISIZE of the last member is a good size hint for the common single-member case */
                if iInLen >= 18 then
                do:
                    iHint = minimum(get-unsigned-long(mIn, iInLen - 3), minimum(MaxOutput, iInLen * 16 + 65536)).
                    if iHint > iInit then oOut:Reserve(iHint - iInit).
                end.
                GunzipMembers().
            end.
            else if pcKind = "zlib" or (pcKind = "deflate" and LooksLikeZlib()) then
                ZlibStream().
            else
                InflateStream(1).
            return oOut.
            catch e as Progress.Lang.Error:
                delete object oOut.
                undo, throw e.
            end catch.
            finally:
                FreeWork().
            end finally.
        end.
    end method.

    method private void AllocateWork(poIn as ByteBuffer):
        FreeWork().
        iInLen = poIn:Size.
        set-size(mIn) = iInLen + 16.                   /* zero padding: bit reads may run a little past the end */
        Gallop.Http.ByteBuffer:Track(iInLen + 16).
        set-byte-order(mIn) = little-endian.
        poIn:CopyTo(mIn, 1).
        set-size(mOut) = {&out-size}.
        Gallop.Http.ByteBuffer:Track({&out-size}).
    end method.

    method private void FreeWork():
        if get-size(mIn) > 0 then
        do:
            Gallop.Http.ByteBuffer:Track(- get-size(mIn)).
            set-size(mIn) = 0.
        end.
        if get-size(mOut) > 0 then
        do:
            Gallop.Http.ByteBuffer:Track(- get-size(mOut)).
            set-size(mOut) = 0.
        end.
    end method.

    method private logical LooksLikeZlib():
        define variable iCmf as integer no-undo.
        define variable iFlg as integer no-undo.
        if iInLen < 2 then return false.
        assign iCmf = get-byte(mIn, 1)
               iFlg = get-byte(mIn, 2).
        return (iCmf mod 16) = 8 and ((iCmf * 256 + iFlg) mod 31) = 0.
    end method.

    method private void ZlibStream():
        define variable iCmf  as integer no-undo.
        define variable iFlg  as integer no-undo.
        define variable iNext as int64   no-undo.
        define variable iWant as int64   no-undo.
        if iInLen < 6 then undo, throw new DecompressionError("zlib data is truncated").
        assign iCmf = get-byte(mIn, 1)
               iFlg = get-byte(mIn, 2).
        if (iCmf mod 16) <> 8 or ((iCmf * 256 + iFlg) mod 31) <> 0 then
            undo, throw new DecompressionError("Not a zlib stream (bad header)").
        if get-bits(iFlg, 6, 1) = 1 then
            undo, throw new DecompressionError("zlib streams with a preset dictionary are not supported").
        assign lAdler = lVerify  lCrc = false  iAdlerA = 1  iAdlerB = 0.
        iNext = InflateStream(3).
        if iNext + 3 > iInLen then undo, throw new DecompressionError("zlib data is truncated (no checksum)").
        if lVerify then
        do:
            iWant = get-byte(mIn, iNext) * 16777216 + get-byte(mIn, iNext + 1) * 65536
                  + get-byte(mIn, iNext + 2) * 256 + get-byte(mIn, iNext + 3).
            if iWant <> iAdlerB * 65536 + iAdlerA then
                undo, throw new DecompressionError("zlib checksum (Adler-32) mismatch: the data is corrupt").
        end.
    end method.

    method private void GunzipMembers():
        define variable iP       as int64   no-undo initial 1.
        define variable iFlags   as integer no-undo.
        define variable iXlen    as integer no-undo.
        define variable iMembers as integer no-undo.
        define variable i        as int64   no-undo.
        define variable lZeros   as logical no-undo.

        do while iP <= iInLen:
            /* zero padding after the last member is tolerated */
            if iMembers > 0 and get-byte(mIn, iP) = 0 then
            do:
                lZeros = true.
                do i = iP to iInLen:
                    if get-byte(mIn, i) <> 0 then lZeros = false.
                end.
                if lZeros then leave.
            end.
            if iP + 17 > iInLen then
                undo, throw new DecompressionError("gzip data is truncated").
            if get-byte(mIn, iP) <> 31 or get-byte(mIn, iP + 1) <> 139 then
                undo, throw new DecompressionError(if iMembers = 0 then "Not gzip data (bad magic number)"
                                                   else "Unexpected data after the gzip stream").
            if get-byte(mIn, iP + 2) <> 8 then
                undo, throw new DecompressionError("gzip uses an unknown compression method").
            iFlags = get-byte(mIn, iP + 3).
            if get-bits(iFlags, 6, 3) <> 0 then
                undo, throw new DecompressionError("gzip header has reserved flag bits set").
            iP = iP + 10.
            if get-bits(iFlags, 3, 1) = 1 then                 /* FEXTRA */
            do:
                if iP + 1 > iInLen then undo, throw new DecompressionError("gzip header is truncated").
                iXlen = get-unsigned-short(mIn, iP).
                iP = iP + 2 + iXlen.
            end.
            if get-bits(iFlags, 4, 1) = 1 then iP = SkipZeroTerminated(iP).   /* FNAME */
            if get-bits(iFlags, 5, 1) = 1 then iP = SkipZeroTerminated(iP).   /* FCOMMENT */
            if get-bits(iFlags, 2, 1) = 1 then iP = iP + 2.                   /* FHCRC */
            if iP > iInLen then undo, throw new DecompressionError("gzip header is truncated").

            assign lCrc = lVerify  lAdler = false  iCrc = Gallop.Http.Compression.Crc32:Initial  iMember = 0.
            iP = InflateStream(iP).
            if iP + 7 > iInLen then undo, throw new DecompressionError("gzip data is truncated (no trailer)").
            if lVerify and Gallop.Http.Compression.Crc32:Finish(iCrc) <> get-unsigned-long(mIn, iP) then
                undo, throw new DecompressionError("gzip checksum (CRC-32) mismatch: the data is corrupt").
            if (iMember modulo 4294967296) <> get-unsigned-long(mIn, iP + 4) then
                undo, throw new DecompressionError("gzip length (ISIZE) mismatch: the data is corrupt or truncated").
            iP = iP + 8.
            iMembers = iMembers + 1.
        end.
    end method.

    method private int64 SkipZeroTerminated(piFrom as int64):
        define variable i as int64 no-undo.
        do i = piFrom to iInLen:
            if get-byte(mIn, i) = 0 then return i + 1.
        end.
        undo, throw new DecompressionError("gzip header is truncated").
    end method.

    /* ---------------------------------------------------------------- deflate */

    /* Inflate the deflate stream that starts at byte piStart; returns the byte after it. */
    method private int64 InflateStream(piStart as int64):
        define variable iFinal as integer no-undo.
        define variable iType  as integer no-undo.
        assign iPos = piStart  iOff = 0  iOut = 1  iFlushNext = 1.
        repeat:
            iFinal = Bits(1).
            iType  = Bits(2).
            case iType:
                when 0 then StoredBlock().
                when 1 then
                do:
                    FixedTables().
                    Codes().
                end.
                when 2 then
                do:
                    DynamicTables().
                    Codes().
                end.
                otherwise
                    undo, throw new DecompressionError("Invalid deflate block type").
            end case.
            if iFinal = 1 then leave.
        end.
        Flush().
        if iOff > 0 then assign iPos = iPos + 1  iOff = 0.
        if iPos - 1 > iInLen then
            undo, throw new DecompressionError("Compressed data is truncated").
        return iPos.
    end method.

    /* Read pn (0-13) bits; slow path for headers. */
    method private integer Bits(pn as integer):
        define variable w as int64   no-undo.
        define variable r as integer no-undo.
        if pn = 0 then return 0.
        if iPos > iInLen then undo, throw new DecompressionError("Compressed data is truncated").
        w = get-int64(mIn, iPos).
        r = get-bits(w, iOff + 1, pn).
        iOff = iOff + pn.
        assign iPos = iPos + aByte[iOff + 1]
               iOff = aBit[iOff + 1].
        return r.
    end method.

    /* Decode one symbol of a code set slowly (code-length alphabet). */
    method private integer SymbolSlow(piSet as integer):
        define variable w    as int64   no-undo.
        define variable iOf  as integer no-undo.
        define variable iSym as integer no-undo.
        if iPos > iInLen then undo, throw new DecompressionError("Compressed data is truncated").
        w = get-int64(mIn, iPos).
        iOf = iOff.
        iSym = DecodeSlow(piSet, w, input-output iOf).
        if iSym < 0 then undo, throw new DecompressionError("Invalid Huffman code in deflate data").
        assign iPos = iPos + aByte[iOf + 1]
               iOff = aBit[iOf + 1].
        return iSym.
    end method.

    /* Canonical Huffman decode one bit at a time starting at bit piOff of pw; -1 if no code matches. */
    method private integer DecodeSlow(piSet as integer, pw as int64, input-output piOff as integer):
        define variable iCode  as integer no-undo.
        define variable iFirst as integer no-undo.
        define variable iIndex as integer no-undo.
        define variable iCount as integer no-undo.
        define variable l      as integer no-undo.
        do l = 1 to 15:
            iCode  = iCode * 2 + get-bits(pw, piOff + l, 1).
            iCount = aCnt[piSet * 16 + l + 1].
            if iCode - iCount < iFirst then
            do:
                piOff = piOff + l.
                return aSorted[piSet * 320 + iIndex + (iCode - iFirst) + 1].
            end.
            assign iIndex = iIndex + iCount
                   iFirst = (iFirst + iCount) * 2.
        end.
        return -1.
    end method.

    /* Build decoding structures for the code whose lengths are aLens[piFirst .. piFirst + piCount - 1]. */
    method private void BuildCode(piSet as integer, piFirst as integer, piCount as integer, plFast as logical):
        define variable aOffs  as integer extent 17 no-undo.
        define variable aNext  as integer extent 17 no-undo.
        define variable l      as integer no-undo.
        define variable s      as integer no-undo.
        define variable iLeft  as integer no-undo.
        define variable iBase  as integer no-undo.
        define variable iCode  as integer no-undo.
        define variable iRev   as integer no-undo.
        define variable iCc    as integer no-undo.
        define variable iBit   as integer no-undo.
        define variable k      as integer no-undo.
        define variable iCodes as integer no-undo.

        do l = 0 to 15:
            aCnt[piSet * 16 + l + 1] = 0.
        end.
        do s = 0 to piCount - 1:
            l = aLens[piFirst + s].
            aCnt[piSet * 16 + l + 1] = aCnt[piSet * 16 + l + 1] + 1.
        end.
        iCodes = piCount - aCnt[piSet * 16 + 1].
        iLeft = 1.
        do l = 1 to 15:
            iLeft = iLeft * 2 - aCnt[piSet * 16 + l + 1].
            if iLeft < 0 then undo, throw new DecompressionError("Over-subscribed Huffman code in deflate data").
        end.
        if iLeft > 0 and iCodes > 1 then undo, throw new DecompressionError("Incomplete Huffman code in deflate data").

        aOffs[2] = 0.
        do l = 1 to 14:
            aOffs[l + 2] = aOffs[l + 1] + aCnt[piSet * 16 + l + 1].
        end.
        do s = 0 to piCount - 1:
            l = aLens[piFirst + s].
            if l > 0 then
            do:
                aSorted[piSet * 320 + aOffs[l + 1] + 1] = s.
                aOffs[l + 1] = aOffs[l + 1] + 1.
            end.
        end.

        if not plFast then return.

        iBase = piSet * 1024.
        do k = 1 to 1024:
            aFastLen[iBase + k] = 0.
        end.
        iCode = 0.
        do l = 1 to 15:
            iCode = (iCode + (if l = 1 then 0 else aCnt[piSet * 16 + l])) * 2.
            aNext[l + 1] = iCode.
        end.
        do s = 0 to piCount - 1:
            l = aLens[piFirst + s].
            if l = 0 then next.
            iCode = aNext[l + 1].
            aNext[l + 1] = iCode + 1.
            if l > {&fast-bits} then next.
            iRev = 0.
            iCc = iCode.
            do iBit = 1 to l:
                assign iRev = iRev * 2 + (iCc mod 2)
                       iCc  = truncate(iCc / 2, 0).
            end.
            k = iRev.
            do while k <= 1023:
                assign aFastSym[iBase + k + 1] = s
                       aFastLen[iBase + k + 1] = l
                       k = k + aPow2[l + 1].
            end.
        end.
    end method.

    method private void FixedTables():
        define variable i as integer no-undo.
        do i = 1 to 144:
            aLens[i] = 8.
        end.
        do i = 145 to 256:
            aLens[i] = 9.
        end.
        do i = 257 to 280:
            aLens[i] = 7.
        end.
        do i = 281 to 288:
            aLens[i] = 8.
        end.
        do i = 289 to 320:
            aLens[i] = 5.
        end.
        BuildCode(0, 1, 288, true).
        BuildCode(1, 289, 32, true).
    end method.

    method private void DynamicTables():
        define variable iLit   as integer no-undo.
        define variable iDist  as integer no-undo.
        define variable iCl    as integer no-undo.
        define variable i      as integer no-undo.
        define variable iTotal as integer no-undo.
        define variable iSym   as integer no-undo.
        define variable iRep   as integer no-undo.
        define variable iVal   as integer no-undo.

        assign iLit  = Bits(5) + 257
               iDist = Bits(5) + 1
               iCl   = Bits(4) + 4.
        if iLit > 286 or iDist > 30 then
            undo, throw new DecompressionError("Invalid number of deflate length/distance codes").
        do i = 321 to 339:
            aLens[i] = 0.
        end.
        do i = 1 to iCl:
            aLens[321 + aClOrder[i]] = Bits(3).
        end.
        BuildCode(2, 321, 19, false).

        iTotal = iLit + iDist.
        i = 0.
        do while i < iTotal:
            iSym = SymbolSlow(2).
            if iSym < 16 then
            do:
                i = i + 1.
                aLens[i] = iSym.
                next.
            end.
            if iSym = 16 then
            do:
                if i = 0 then undo, throw new DecompressionError("Invalid deflate code lengths (repeat with no previous)").
                assign iVal = aLens[i]  iRep = 3 + Bits(2).
            end.
            else if iSym = 17 then
                assign iRep = 3 + Bits(3)  iVal = 0.
            else
                assign iRep = 11 + Bits(7)  iVal = 0.
            if i + iRep > iTotal then undo, throw new DecompressionError("Invalid deflate code lengths (too many)").
            do while iRep > 0:
                assign i = i + 1  aLens[i] = iVal  iRep = iRep - 1.
            end.
        end.
        if aLens[257] = 0 then undo, throw new DecompressionError("Deflate block has no end-of-block code").
        BuildCode(0, 1, iLit, true).
        BuildCode(1, iLit + 1, iDist, true).
    end method.

    method private void StoredBlock():
        define variable iLen   as integer no-undo.
        define variable iNLen  as integer no-undo.
        define variable iTake  as int64   no-undo.
        if iOff > 0 then assign iPos = iPos + 1  iOff = 0.
        if iPos + 3 > iInLen then undo, throw new DecompressionError("Compressed data is truncated").
        assign iLen  = get-unsigned-short(mIn, iPos)
               iNLen = get-unsigned-short(mIn, iPos + 2).
        if iLen + iNLen <> 65535 then undo, throw new DecompressionError("Corrupt stored block (length check failed)").
        iPos = iPos + 4.
        if iPos + iLen - 1 > iInLen then undo, throw new DecompressionError("Compressed data is truncated").
        do while iLen > 0:
            if iOut > {&out-size} then Flush().
            iTake = minimum(iLen, {&out-size} - iOut + 1).
            put-bytes(mOut, iOut) = get-bytes(mIn, iPos, iTake).
            assign iOut = iOut + iTake  iPos = iPos + iTake  iLen = iLen - iTake.
        end.
    end method.

    /* The hot loop: decode literal/length and distance symbols of one block until end-of-block. */
    method private void Codes():
        define variable w       as int64   no-undo.
        define variable iPosL   as int64   no-undo.
        define variable iOffL   as integer no-undo.
        define variable iOutL   as int64   no-undo.
        define variable iCode   as integer no-undo.
        define variable iLen    as integer no-undo.
        define variable iSym    as integer no-undo.
        define variable iMatch  as integer no-undo.
        define variable iDist   as integer no-undo.
        define variable iExtra  as integer no-undo.
        define variable iSrc    as int64   no-undo.
        define variable iDone   as integer no-undo.
        define variable iChunk  as integer no-undo.

        assign iPosL = iPos  iOffL = iOff  iOutL = iOut.
        if iPosL > iInLen then undo, throw new DecompressionError("Compressed data is truncated").
        w = get-int64(mIn, iPosL).

        do while true:
            if iOffL > 8 then
            do:
                assign iPosL = iPosL + aByte[iOffL + 1]
                       iOffL = aBit[iOffL + 1].
                if iPosL > iInLen then undo, throw new DecompressionError("Compressed data is truncated").
                w = get-int64(mIn, iPosL).
            end.
            if iOutL > {&out-size} - 258 then
            do:
                iOut = iOutL.
                Flush().
                iOutL = iOut.
            end.

            iCode = get-bits(w, iOffL + 1, {&fast-bits}).
            iLen = aFastLen[iCode + 1].
            if iLen > 0 then
                assign iSym  = aFastSym[iCode + 1]
                       iOffL = iOffL + iLen.
            else
            do:
                iSym = DecodeSlow(0, w, input-output iOffL).
                if iSym < 0 then undo, throw new DecompressionError("Invalid Huffman code in deflate data").
            end.

            if iSym < 256 then
            do:
                put-byte(mOut, iOutL) = iSym.
                iOutL = iOutL + 1.
                next.
            end.
            if iSym = 256 then leave.
            if iSym > 285 then undo, throw new DecompressionError("Invalid deflate length code").

            iSym = iSym - 256.                 /* 1..29 */
            iExtra = aLenExtra[iSym].
            iMatch = aLenBase[iSym].
            if iExtra > 0 then
                assign iMatch = iMatch + get-bits(w, iOffL + 1, iExtra)
                       iOffL  = iOffL + iExtra.

            iCode = get-bits(w, iOffL + 1, {&fast-bits}).
            iLen = aFastLen[1024 + iCode + 1].
            if iLen > 0 then
                assign iSym  = aFastSym[1024 + iCode + 1]
                       iOffL = iOffL + iLen.
            else
            do:
                iSym = DecodeSlow(1, w, input-output iOffL).
                if iSym < 0 then undo, throw new DecompressionError("Invalid Huffman code in deflate data").
            end.
            if iSym > 29 then undo, throw new DecompressionError("Invalid deflate distance code").
            iSym = iSym + 1.
            iExtra = aDstExtra[iSym].
            iDist = aDstBase[iSym].
            if iExtra > 0 then
                assign iDist  = iDist + get-bits(w, iOffL + 1, iExtra)
                       iOffL  = iOffL + iExtra.
            if iDist > iOutL - 1 then
                undo, throw new DecompressionError("Deflate distance reaches before the start of the data").

            if iDist >= iMatch then
                put-bytes(mOut, iOutL) = get-bytes(mOut, iOutL - iDist, iMatch).
            else
            do:
                /* overlapping run: the pattern repeats every iDist bytes, so copy it forward in doubling pieces */
                iSrc = iOutL - iDist.
                put-bytes(mOut, iOutL) = get-bytes(mOut, iSrc, iDist).
                iDone = iDist.
                do while iDone < iMatch:
                    iChunk = minimum(iDone, iMatch - iDone).
                    put-bytes(mOut, iOutL + iDone) = get-bytes(mOut, iSrc, iChunk).
                    iDone = iDone + iChunk.
                end.
            end.
            iOutL = iOutL + iMatch.
        end.

        assign iPos = iPosL + aByte[iOffL + 1]
               iOff = aBit[iOffL + 1]
               iOut = iOutL.
    end method.

    /* Append everything produced so far to the result, check the cap, update checksums, keep 32 KB of history. */
    method private void Flush():
        define variable iCount as int64 no-undo.
        iCount = iOut - iFlushNext.
        if iCount > 0 then
        do:
            if oOut:Size + iCount > MaxOutput then
                undo, throw new DecodedSizeLimitError(substitute("Decoded body would exceed the limit of &1 bytes", MaxOutput)).
            if lCrc then Gallop.Http.Compression.Crc32:Update(mOut, iFlushNext, iOut - 1, input-output iCrc).
            if lAdler then AdlerUpdate(iFlushNext, iOut - 1).
            oOut:Append(mOut, iFlushNext, iCount).
            iMember = iMember + iCount.
        end.
        if iOut - 1 > {&window} then
        do:
            put-bytes(mOut, 1) = get-bytes(mOut, iOut - {&window}, {&window}).
            iOut = {&window} + 1.
        end.
        iFlushNext = iOut.
    end method.

    method private void AdlerUpdate(piFrom as int64, piTo as int64):
        define variable i as int64 no-undo.
        define variable a as int64 no-undo.
        define variable b as int64 no-undo.
        assign a = iAdlerA  b = iAdlerB.
        do i = piFrom to piTo:
            a = a + get-byte(mOut, i).
            b = b + a.
        end.
        assign iAdlerA = a modulo 65521
               iAdlerB = b modulo 65521.
    end method.

end class.
