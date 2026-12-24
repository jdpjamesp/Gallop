# Compression (gzip / deflate)

OpenEdge has no zlib, so Gallop ships its own pure-ABL inflate (`Gallop.Http.Compression.Inflater`).

## Behaviour

- By default every request carries `Accept-Encoding: gzip, deflate` and responses with a `Content-Encoding` of
  `gzip`, `x-gzip`, `deflate` (zlib-wrapped, or raw - both are accepted) or `identity` are decompressed.
  Comma lists (`gzip, gzip`) are undone in reverse order. Multi-member gzip is concatenated; trailing zero padding is ignored.
- `Response:Headers` is the **decoded view**: `Content-Encoding` and `Content-Length` are removed, everything else
  stays. `Response:RawHeaders` always has every header exactly as the server sent it, and `Response:WasDecoded` tells
  you whether decoding happened. No header is ever dropped from `RawHeaders`.
- Turn it off with `Client:Decompress = false` (the request then says `Accept-Encoding: identity`).
- If your request sets its own `Accept-Encoding`, Gallop respects it and returns the body **as sent** (undecoded);
  `new ContentDecoder():Decode(oResp:Body, "gzip")` returns a decoded `ByteBuffer` if you want to do it yourself. A default
  `Accept-Encoding` in `Client:DefaultHeaders` counts as your own too.
- A coding Gallop does not know (`br`, `zstd`...) is never requested; if a server sends one anyway the body and headers
  are returned untouched.

## Errors

| Error | When |
|---|---|
| `DecompressionError` (a `ProtocolError`) | corrupt, truncated or inconsistent data: bad header, invalid Huffman code, distance before the start, CRC-32/Adler-32 mismatch, wrong gzip length (ISIZE), trailing garbage |
| `DecodedSizeLimitError` (a `DecompressionError`) | the decoded body would exceed `Client:MaxDecodedSize` (default 512 MiB) - the decompression-bomb guard |

The limit is checked as output is produced, so a bomb is stopped after at most a few hundred KB beyond the limit.

## Checksums and speed

ABL has no bitwise operators, so a CRC-32 costs about 1 µs per decoded byte (Adler-32 about 0.4 µs), while
inflating itself runs at roughly 10 MB/s of output. Verifying checksums on a big download would make it ~15x slower,
so `Client:ChecksumLimit` (default 256 KB of **compressed** data) bounds it: up to that size CRC-32/Adler-32 are
verified (`VerifyChecksum`, default true); above it, structural validation of the whole stream and the gzip length
check still apply but the checksum is skipped. Set `ChecksumLimit` very high to always verify, or `VerifyChecksum = false`
to never verify. TLS/TCP already protect the bytes in transit.

The CRC lookup tables (about 65 KB) are built on first use and kept for the session (reported in
`ByteBuffer:AllocatedBytes`); `Crc32:ReleaseTables()` frees them.

## Design notes (why it is fast enough)

Bits are read 8 bytes at a time with `get-int64`/`get-bits`; codes of up to 10 bits decode with a single table
lookup; matches are copied with `put-bytes`/`get-bytes` (doubling for overlapping runs); output goes through a 256 KB
work buffer that also holds the 32 KB window and is appended to the result in bulk.
