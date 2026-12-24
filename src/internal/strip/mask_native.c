#include <moonbit.h>
#include <stdlib.h>
#include <string.h>

#if (defined(__SSE2__) || defined(_M_X64)) && !defined(__TINYC__)
#include <emmintrin.h>
#define MOONBIT_TS_MASK_SSE2 1
#endif

/* Preserve complete U+2028/U+2029 sequences, which cannot start inside a rune.
 */
static int32_t mask_byte(uint8_t *output, const uint8_t *input, int32_t pos,
                         int32_t length) {
  uint8_t byte = input[pos];
  if (byte == 0xe2 && length - pos >= 3 && input[pos + 1] == 0x80 &&
      (input[pos + 2] & 0xfe) == 0xa8) {
    memcpy(output + pos, input + pos, 3);
    return pos + 3;
  }
  output[pos] = ((byte == '\r') | (byte == '\n')) ? byte : ' ';
  return pos + 1;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t moonbit_ts_mask_declaration(const uint8_t *input,
                                            int32_t offset, int32_t length,
                                            int32_t prefix) {
  const int32_t size = Moonbit_array_length(input);
  if (offset < 0 || offset > size || length < 0 || length > size - offset ||
      prefix < 0 || prefix > length) {
    abort();
  }

  input += offset;
  moonbit_bytes_t output = moonbit_make_bytes_raw(length);
  memcpy(output, input, (size_t)prefix);
  int32_t pos = prefix;
#if defined(MOONBIT_TS_MASK_SSE2)
  const __m128i cr = _mm_set1_epi8('\r');
  const __m128i lf = _mm_set1_epi8('\n');
  const __m128i space = _mm_set1_epi8(' ');
  const __m128i lead = _mm_set1_epi8((char)0xe2);
  while (length - pos >= 16) {
    const __m128i bytes = _mm_loadu_si128((const __m128i *)(input + pos));
    if (_mm_movemask_epi8(_mm_cmpeq_epi8(bytes, lead)) != 0) {
      const int32_t end = pos + 16;
      do {
        pos = mask_byte(output, input, pos, length);
      } while (pos < end);
    } else {
      const __m128i keep =
          _mm_or_si128(_mm_cmpeq_epi8(bytes, cr), _mm_cmpeq_epi8(bytes, lf));
      const __m128i masked = _mm_or_si128(_mm_and_si128(bytes, keep),
                                          _mm_andnot_si128(keep, space));
      _mm_storeu_si128((__m128i *)(output + pos), masked);
      pos += 16;
    }
  }
#endif
  while (pos < length) {
    pos = mask_byte(output, input, pos, length);
  }
  return output;
}
