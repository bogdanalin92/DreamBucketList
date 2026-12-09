/// 32-bit FNV-1a over UTF-16 code units. Unlike [String.hashCode] it gives the
/// same value on every run, so anything derived from it never reshuffles.
int stableHash(String s) {
  var h = 0x811c9dc5;
  for (final unit in s.codeUnits) {
    h = ((h ^ unit) * 0x01000193) & 0xffffffff;
  }
  return h;
}
