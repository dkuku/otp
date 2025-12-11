    Author: [Daniel Kukuła] <daniel.kuku(at)gmail(dot)com>
    Status: Draft
    Type: Standards Track
    Created: 11-Dec-2025
    Erlang-Version: OTP-28.2
    Post-History:

EEP 079: ASCII Integer Binary Type for Bit Syntax #
====================================================

Abstract #
----------

This EEP proposes adding a new `ascii_integer` type to Erlang's bit
syntax for directly matching and constructing decimal ASCII digit
sequences as integers.  This eliminates the need for intermediate
binary/list conversions when parsing text-based protocols and formats
containing numeric fields.

Rationale #
-----------

Many text-based protocols and data formats encode integers as sequences
of ASCII decimal digits.  Examples include:

- RFC 3339 timestamps: `"2025-12-11T09:30:00"`
- HTTP headers: `Content-Length: 12345`
- CSV/TSV files with numeric columns
- PAX tar extended headers
- URI port numbers: `http://example.com:8080/`
- JSON number parsing
- Log file timestamps

Currently, extracting an integer from such formats requires:

```erlang
%% Current approach - requires intermediate binary and BIF call
<<YearBin:4/binary, $-, MonthBin:2/binary, $-, DayBin:2/binary>> = Date,
Year = binary_to_integer(YearBin),
Month = binary_to_integer(MonthBin),
Day = binary_to_integer(DayBin)
```

With `ascii_integer`, this becomes:

```erlang
%% New approach - direct extraction
<<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-, Day:2/ascii_integer>> = Date
```

This provides:

1. **Cleaner syntax** - Single pattern match instead of multiple steps
2. **Better performance** - No intermediate binary allocation, inline
   digit-to-integer conversion in the emulator/JIT
3. **Consistency** - Follows the pattern of existing types like `utf8`

Specification #
---------------

### Syntax

The `ascii_integer` type is used in bit syntax patterns and expressions:

```erlang
%% Fixed size matching (Size in bytes)
<<Value:Size/ascii_integer>>

%% Greedy matching (consume all consecutive digits)
<<Value/ascii_integer>>

%% With explicit unit (default unit is 8, i.e., bytes)
<<Value:Size/ascii_integer-unit:8>>
```

### Matching Semantics

**Fixed Size Mode** (`<<Value:N/ascii_integer>>`):

- Matches exactly `N` bytes
- All `N` bytes must be ASCII digits (`$0` to `$9`)
- Leading zeros are valid: `<<"007">>` matches as `7`
- Fails if any byte is not a digit or insufficient bytes remain

**Greedy Mode** (`<<Value/ascii_integer>>`):

- Consumes consecutive ASCII digit bytes until a non-digit is encountered
- Must match at least one digit (fails on empty or leading non-digit)
- Stops at first non-digit byte, which remains in the binary for
  subsequent pattern elements

### Construction Semantics

**Fixed Size Mode** (`<<Value:N/ascii_integer>>`):

- Produces exactly `N` ASCII digit bytes
- Pads with leading zeros if the value requires fewer digits
- Fails if the value requires more than `N` digits
- Example: `<<7:4/ascii_integer>>` produces `<<"0007">>`

**Greedy/All Mode** (`<<Value/ascii_integer>>`):

- Produces the minimum number of digits needed
- No leading zeros (except for zero itself)
- Example: `<<42/ascii_integer>>` produces `<<"42">>`
- Example: `<<0/ascii_integer>>` produces `<<"0">>`

### Size and Unit

The size specifier in `<<Value:Size/ascii_integer>>` represents the
number of bytes (ASCII digits) to match or produce, not bits.  This
is because the default unit for `ascii_integer` is 8 (one byte per
digit).

```erlang
<<Year:4/ascii_integer>>      %% Matches 4 bytes (4 digits), e.g., "2025"
<<Month:2/ascii_integer>>     %% Matches 2 bytes (2 digits), e.g., "12"
```

This is analogous to how `binary` type works with default unit:8.

### Constraints

- Only non-negative integers are supported (unsigned)
- The `signed` and `little`/`big` endian specifiers are ignored
  (ASCII integers are inherently big-endian decimal)
- Only valid for byte-aligned binary positions

### Type Inference

The compiler infers that matched values are non-negative integers,
enabling optimizations in subsequent code.

Examples #
----------

### Date/Time Parsing

```erlang
%% ISO 8601 date
parse_date(<<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-,
             Day:2/ascii_integer>>) ->
    {Year, Month, Day}.

%% RFC 3339 timestamp (as used in calendar:rfc3339_to_system_time/2)
parse_timestamp(<<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-,
                  Day:2/ascii_integer, _T,
                  Hour:2/ascii_integer, $:, Min:2/ascii_integer, $:,
                  Sec:2/ascii_integer, Rest/binary>>) ->
    {{Year, Month, Day}, {Hour, Min, Sec}, Rest}.
```

### Protocol Parsing

```erlang
%% IP address
parse_ip(<<A/ascii_integer, $., B/ascii_integer, $.,
           C/ascii_integer, $., D/ascii_integer>>) ->
    {A, B, C, D}.

%% HTTP Content-Length style header value
parse_header_value(<<Value/ascii_integer, "\r\n", Rest/binary>>) ->
    {Value, Rest}.
```

### TAR PAX Headers

```erlang
%% As used in erl_tar for PAX extended headers
parse_pax_size(Bin) ->
    <<Size/ascii_integer>> = Bin,
    Size.
```

### Binary Construction

```erlang
%% Format a date
format_date(Year, Month, Day) ->
    <<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-,
      Day:2/ascii_integer>>.

%% format_date(2025, 1, 5) =:= <<"2025-01-05">>
```

Performance Considerations #
----------------------------

The `ascii_integer` type is expected to provide performance benefits
in scenarios involving:

1. **JSON Parsing** - The `json` module currently uses
   `binary_to_integer/1` on extracted binary slices.  While the
   current implementation is already efficient, `ascii_integer` could
   eliminate the slice extraction step entirely for integer fields.

2. **Calendar/Timestamp Parsing** - RFC 3339 parsing in
   `calendar:rfc3339_to_system_time/2` could benefit directly.

3. **TAR File Handling** - PAX header parsing in `erl_tar` uses
   decimal ASCII integers extensively.

4. **URI Parsing** - Port number extraction in `uri_string` could
   benefit.

5. **Log Processing** - Applications parsing log files with embedded
   timestamps and numeric fields.

6. **CSV/Data Import** - Bulk parsing of numeric columns in
   text-based data formats.

The JIT compiler generates optimized inline code for the digit-to-
integer conversion, avoiding function call overhead and intermediate
allocations.

Benchmark Results #
-------------------

Benchmarks were run with 500,000 iterations on a 64-bit Linux system
with JIT enabled.  Results compare `ascii_integer` bit syntax against
the original stdlib implementations.

| Benchmark                      | ascii_integer | Original     | Speedup |
|--------------------------------|---------------|--------------|---------|
| calendar:rfc3339 (binary)      | 0.03 μs       | 0.07 μs      | 2.0x    |
| calendar:rfc3339 (list)        | 0.09 μs       | 0.10 μs      | 1.1x    |
| Variable Length Integer        | 0.02 μs       | 0.11 μs      | 6.5x    |
| IP Address Parsing             | 0.02 μs       | 0.21 μs      | 9.0x    |
| RFC3339 Construction           | 0.11 μs       | 0.28 μs      | 2.5x    |

**Benchmark descriptions:**

- **calendar:rfc3339 (binary)**: Parse `<<"2025-12-11T09:30:45Z">>`
  into `{{Year, Month, Day}, {Hour, Min, Sec}}` - compares against
  the original `calendar:rfc3339_to_system_time_bin/2` implementation
  which uses `binary_to_integer/1`

- **calendar:rfc3339 (list)**: Parse `"2025-12-11T09:30:45Z"` -
  compares against `calendar:rfc3339_to_system_time_list/2` which
  uses `list_to_integer/1`

- **Variable Length Integer**: Parse `"12345-rest"` extracting the
  integer and remaining binary using greedy mode - compares against
  `binary:split/2` + `binary_to_integer/1`

- **IP Address Parsing**: Parse `"192.168.1.100"` into `{A, B, C, D}`
  using greedy mode - compares against `binary:split/3` with `[global]`
  + `binary_to_integer/1`

- **RFC3339 Construction**: Build `<<"2024-12-11T09:19:05Z">>` from
  system time - compares against `calendar:system_time_to_rfc3339/2`

**Analysis:**

The speedup varies depending on the use case:

- **Fixed-size parsing** (calendar:rfc3339 binary): ~2x speedup.
  The `binary_to_integer/1` BIF is already highly optimized, so the
  main benefit is avoiding intermediate binary slice creation.

- **List input** (calendar:rfc3339 list): Minimal speedup (~1.1x).
  The overhead of `list_to_binary/1` conversion negates most gains,
  though the resulting code is still cleaner.

- **Greedy parsing** (IP address, variable length): Significant
  6-9x speedup.  The traditional approach requires `binary:split/2` or
  `binary:split/3` to find delimiters, then `binary_to_integer/1` on
  each part.  `ascii_integer` combines delimiter detection and
  conversion in a single pass.

- **Construction**: ~2.5x speedup.  Comparing against the stdlib
  `calendar:system_time_to_rfc3339/2` function which uses iolist
  construction with `integer_to_list/1` and manual zero-padding.

Reference Implementation #
--------------------------

The reference implementation includes:

1. **Emulator support** (`erts/emulator/beam/erl_bits.c`):
   - `erts_bs_get_ascii_integer()` for matching
   - `erts_bs_put_ascii_integer()` for construction

2. **JIT support** (x86 and ARM):
   - Inline digit parsing for aligned cases
   - Fallback to C helper for unaligned cases

3. **Compiler support**:
   - New BEAM opcodes: `bs_get_ascii_integer/7`, `bs_skip_ascii_integer/6`
   - Type inference in `beam_ssa_type`
   - Code generation in `beam_ssa_codegen`
   - Validation in `beam_validator`

4. **Standard library support**:
   - `erl_bits.erl` - Type definitions
   - `erl_lint.erl` - Syntax validation
   - `eval_bits.erl` - Interpreter support

5. **Usage examples**:
   - `calendar.erl` - RFC 3339 parsing
   - `erl_tar.erl` - PAX header parsing

Backwards Compatibility #
-------------------------

This is a purely additive change.  Existing code is unaffected.  The
new type uses a previously unused type name in the bit syntax.

Code using `ascii_integer` will not compile or run on older OTP
versions, which is the expected behavior for new language features.

Edge Cases and Limitations #
----------------------------

1. **Negative integers**: Not supported.  Use regular `integer` type
   with manual sign handling if needed.

2. **Overflow**: Values exceeding the small integer range will cause
   match failure in patterns.  For construction, values that don't
   fit in the specified width will fail.

3. **Empty match**: Greedy mode requires at least one digit.
   `<<N/ascii_integer>> = <<>>` will fail.

4. **Non-byte-aligned**: Only byte-aligned matching is supported.
   Attempting to use with non-8 unit will fail.

5. **Small integer limitation**: The reference implementation is
   optimized for small integers (up to approximately 19 decimal
   digits on 64-bit systems).  This covers the vast majority of
   practical use cases (dates, ports, Content-Length headers, etc.).
   The implementation can be extended to support arbitrary precision
   integers (bignums) in the future if needed.  For very large
   numbers in current code, use `binary_to_integer/1`.

Future Extensions #
-------------------

Potential future enhancements (not part of this EEP):

1. **Bignum support**: Allow matching/construction of arbitrary
   precision integers

2. **Signed support**: to handle optional leading `-` or `+`

Copyright #
-----------

This document is placed in the public domain or under the
CC0-1.0-Universal license, whichever is more permissive.
