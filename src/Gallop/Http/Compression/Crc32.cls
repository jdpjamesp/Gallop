/* Backport of Gallop 0.1.3 (https://github.com/jdpjamesp/Gallop, MIT) for OpenEdge 11.x. */
/* CRC-32 (the gzip checksum) without bitwise operators: ABL has no XOR, so the register is kept as four
   byte lanes and XOR is a lookup in a 64 KB byte table. The tables are built on first use and shared by the
   whole session (about 65 KB, reported to ByteBuffer:AllocatedBytes); ReleaseTables() frees them.
   Usage: iReg = Crc32:Initial. Crc32:Update(mem, from, to, input-output iReg). iCrc = Crc32:Finish(iReg). */
using Gallop.Http.ByteBuffer.

block-level on error undo, throw.

class Gallop.Http.Compression.Crc32:

    &scoped-define xor-bytes 65536
    &scoped-define tbl-bytes 1024

    define private static variable mXor as memptr no-undo.   /* byte xor: mXor[a * 256 + b + 1] = a xor b */
    define private static variable mTbl as memptr no-undo.   /* 256 entries x 4 lanes (low lane first) */

    define public static property Initial as int64 no-undo initial 4294967295
        get.

    /* Final register value to CRC (the register is kept un-inverted, so inverting is a subtraction). */
    method public static int64 Finish(piRegister as int64):
        return 4294967295 - piRegister.
    end method.

    method public static logical TablesBuilt():
        return get-size(mXor) > 0.
    end method.

    method public static void ReleaseTables():
        if get-size(mXor) > 0 then
        do:
            set-size(mXor) = 0.
            Gallop.Http.ByteBuffer:Track(- {&xor-bytes}).
        end.
        if get-size(mTbl) > 0 then
        do:
            set-size(mTbl) = 0.
            Gallop.Http.ByteBuffer:Track(- {&tbl-bytes}).
        end.
    end method.

    method private static void BuildTables():
        define variable aX4 as integer extent 256 no-undo.
        define variable aHi as integer extent 256 no-undo.
        define variable aLo as integer extent 256 no-undo.
        define variable x as integer no-undo.
        define variable y as integer no-undo.
        define variable k as integer no-undo.
        define variable r as integer no-undo.
        define variable p as integer no-undo.
        define variable a as integer no-undo.
        define variable b as integer no-undo.
        define variable n as integer no-undo.
        define variable c0 as integer no-undo.
        define variable c1 as integer no-undo.
        define variable c2 as integer no-undo.
        define variable c3 as integer no-undo.
        define variable lLsb as logical no-undo.

        /* 4-bit xor by bits, then 8-bit xor from two nibble lookups */
        do x = 0 to 15:
            do y = 0 to 15:
                r = 0.
                p = 1.
                do k = 0 to 3:
                    if (truncate(x / p, 0) mod 2) <> (truncate(y / p, 0) mod 2) then r = r + p.
                    p = p * 2.
                end.
                aX4[x * 16 + y + 1] = r.
            end.
        end.
        do x = 0 to 255:
            assign aHi[x + 1] = truncate(x / 16, 0)
                   aLo[x + 1] = x mod 16.
        end.

        do on error undo, throw:
            set-size(mXor) = {&xor-bytes}.
            Gallop.Http.ByteBuffer:Track({&xor-bytes}).
            set-size(mTbl) = {&tbl-bytes}.
            Gallop.Http.ByteBuffer:Track({&tbl-bytes}).

            do a = 0 to 255:
                do b = 0 to 255:
                    put-byte(mXor, a * 256 + b + 1) = aX4[aHi[a + 1] * 16 + aHi[b + 1] + 1] * 16
                                                    + aX4[aLo[a + 1] * 16 + aLo[b + 1] + 1].
                end.
            end.

            /* CRC table: 8 shifts of the byte through polynomial 0xEDB88320 (lanes 0x20 0x83 0xB8 0xED) */
            do n = 0 to 255:
                assign c0 = n  c1 = 0  c2 = 0  c3 = 0.
                do k = 1 to 8:
                    lLsb = (c0 mod 2) = 1.
                    assign c0 = truncate(c0 / 2, 0) + (c1 mod 2) * 128
                           c1 = truncate(c1 / 2, 0) + (c2 mod 2) * 128
                           c2 = truncate(c2 / 2, 0) + (c3 mod 2) * 128
                           c3 = truncate(c3 / 2, 0).
                    if lLsb then
                        assign c0 = get-byte(mXor, c0 * 256 + 32  + 1)
                               c1 = get-byte(mXor, c1 * 256 + 131 + 1)
                               c2 = get-byte(mXor, c2 * 256 + 184 + 1)
                               c3 = get-byte(mXor, c3 * 256 + 237 + 1).
                end.
                put-byte(mTbl, n * 4 + 1) = c0.
                put-byte(mTbl, n * 4 + 2) = c1.
                put-byte(mTbl, n * 4 + 3) = c2.
                put-byte(mTbl, n * 4 + 4) = c3.
            end.
            catch e as Progress.Lang.Error:
                ReleaseTables().
                undo, throw e.
            end catch.
        end.
    end method.

    /* Fold bytes piFrom..piTo (1-based, inclusive) of pmData into the register. */
    method public static void Update(pmData as memptr, piFrom as int64, piTo as int64,
                                     input-output piRegister as int64):
        define variable i as int64 no-undo.
        define variable iT as integer no-undo.
        define variable c0 as integer no-undo.
        define variable c1 as integer no-undo.
        define variable c2 as integer no-undo.
        define variable c3 as integer no-undo.

        if piTo < piFrom then return.
        if get-size(mXor) = 0 then BuildTables().
        assign c0 = get-bits(piRegister, 1, 8)
               c1 = get-bits(piRegister, 9, 8)
               c2 = get-bits(piRegister, 17, 8)
               c3 = get-bits(piRegister, 25, 8).
        do i = piFrom to piTo:
            iT = get-byte(mXor, c0 * 256 + get-byte(pmData, i) + 1) * 4.
            assign c0 = get-byte(mXor, c1 * 256 + get-byte(mTbl, iT + 1) + 1)
                   c1 = get-byte(mXor, c2 * 256 + get-byte(mTbl, iT + 2) + 1)
                   c2 = get-byte(mXor, c3 * 256 + get-byte(mTbl, iT + 3) + 1)
                   c3 = get-byte(mTbl, iT + 4).
        end.
        piRegister = c0 + c1 * 256 + c2 * 65536 + c3 * 16777216.
    end method.

end class.
