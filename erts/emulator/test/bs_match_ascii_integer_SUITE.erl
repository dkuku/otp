%%
%% %CopyrightBegin%
%%
%% SPDX-License-Identifier: Apache-2.0
%%
%% Copyright Ericsson AB 2025. All Rights Reserved.
%%
%% Licensed under the Apache License, Version 2.0 (the "License");
%% you may not use this file except in compliance with the License.
%% You may obtain a copy of the License at
%%
%%     http://www.apache.org/licenses/LICENSE-2.0
%%
%% Unless required by applicable law or agreed to in writing, software
%% distributed under the License is distributed on an "AS IS" BASIS,
%% WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
%% See the License for the specific language governing permissions and
%% limitations under the License.
%%
%% %CopyrightEnd%
%%
%% Test suite for ascii_integer binary matching type.
%% This type parses ASCII digit bytes directly into integers.
%%

-module(bs_match_ascii_integer_SUITE).

-export([all/0, suite/0, groups/0]).

%% Test cases
-export([
    %% Fixed size tests
    fixed_single_digit/1,
    fixed_multi_digit/1,
    fixed_leading_zeros/1,
    fixed_max_values/1,
    fixed_exact_size/1,
    
    %% Greedy mode tests
    greedy_basic/1,
    greedy_with_delimiter/1,
    greedy_at_end/1,
    greedy_single_digit/1,
    greedy_all_digits/1,
    
    %% Date/time parsing (practical use cases)
    parse_iso_date/1,
    parse_iso_datetime/1,
    parse_http_date/1,
    
    %% Error cases
    error_non_digit/1,
    error_empty/1,
    error_insufficient_bytes/1,
    error_greedy_no_digits/1,
    
    %% Edge cases
    edge_zero/1,
    edge_large_number/1,
    edge_binary_boundaries/1,
    
    %% Combined with other types
    combined_with_integer/1,
    combined_with_binary/1,
    combined_with_utf8/1,
    
    %% Variable size
    variable_size/1,
    
    %% Skip tests
    skip_fixed/1,
    skip_greedy/1
]).

-include_lib("common_test/include/ct.hrl").

suite() ->
    [{ct_hooks,[ts_install_cth]},
     {timetrap, {seconds, 30}}].

groups() ->
    [{fixed_size, [parallel], [
        fixed_single_digit,
        fixed_multi_digit,
        fixed_leading_zeros,
        fixed_max_values,
        fixed_exact_size
    ]},
    {greedy, [parallel], [
        greedy_basic,
        greedy_with_delimiter,
        greedy_at_end,
        greedy_single_digit,
        greedy_all_digits
    ]},
    {practical, [parallel], [
        parse_iso_date,
        parse_iso_datetime,
        parse_http_date
    ]},
    {errors, [parallel], [
        error_non_digit,
        error_empty,
        error_insufficient_bytes,
        error_greedy_no_digits
    ]},
    {edge_cases, [parallel], [
        edge_zero,
        edge_large_number,
        edge_binary_boundaries
    ]},
    {combined, [parallel], [
        combined_with_integer,
        combined_with_binary,
        combined_with_utf8
    ]},
    {skip, [parallel], [
        skip_fixed,
        skip_greedy
    ]}].

all() ->
    [{group, fixed_size},
     {group, greedy},
     {group, practical},
     {group, errors},
     {group, edge_cases},
     {group, combined},
     variable_size,
     {group, skip}].

%%--------------------------------------------------------------------
%% Fixed size tests
%%--------------------------------------------------------------------

fixed_single_digit(_Config) ->
    %% Single digit parsing (size is in bytes for ascii_integer)
    %% Note: literal matching like <<0:1/ascii_integer>> isn't supported,
    %% must extract to variable first
    0 = fixed_1(<<"0">>),
    1 = fixed_1(<<"1">>),
    5 = fixed_1(<<"5">>),
    9 = fixed_1(<<"9">>),
    ok.

fixed_1(<<N:1/ascii_integer>>) -> N.

fixed_multi_digit(_Config) ->
    %% Two digits
    12 = fixed_2(<<"12">>),
    99 = fixed_2(<<"99">>),
    00 = fixed_2(<<"00">>),
    
    %% Three digits
    123 = fixed_3(<<"123">>),
    456 = fixed_3(<<"456">>),
    
    %% Four digits (year)
    2025 = fixed_4(<<"2025">>),
    1999 = fixed_4(<<"1999">>),
    
    %% Six digits
    123456 = fixed_6(<<"123456">>),
    ok.

fixed_2(<<N:2/ascii_integer>>) -> N.
fixed_3(<<N:3/ascii_integer>>) -> N.
fixed_4(<<N:4/ascii_integer>>) -> N.
fixed_6(<<N:6/ascii_integer>>) -> N.

fixed_leading_zeros(_Config) ->
    %% Leading zeros should be preserved in parsing
    7 = fixed_2(<<"07">>),
    1 = fixed_3(<<"001">>),
    42 = fixed_4(<<"0042">>),
    0 = fixed_4(<<"0000">>),
    ok.

fixed_max_values(_Config) ->
    %% Test maximum values for different sizes
    9 = fixed_1(<<"9">>),
    99 = fixed_2(<<"99">>),
    999 = fixed_3(<<"999">>),
    9999 = fixed_4(<<"9999">>),
    99999999 = fixed_8(<<"99999999">>),
    ok.

fixed_8(<<N:8/ascii_integer>>) -> N.

fixed_exact_size(_Config) ->
    %% Ensure exact size matching
    {2025, <<"-rest">>} = fixed_with_rest(<<"2025-rest">>),
    {12, <<"34">>} = fixed_with_rest_2(<<"1234">>),
    ok.

fixed_with_rest(<<Year:4/ascii_integer, Rest/binary>>) -> {Year, Rest}.
fixed_with_rest_2(<<N:2/ascii_integer, Rest/binary>>) -> {N, Rest}.

%%--------------------------------------------------------------------
%% Greedy mode tests
%%--------------------------------------------------------------------

greedy_basic(_Config) ->
    %% Greedy consumes all digits until non-digit
    {123, <<"-">>} = greedy_with_rest(<<"123-">>),
    {4567, <<"abc">>} = greedy_with_rest(<<"4567abc">>),
    {1, <<" ">>} = greedy_with_rest(<<"1 ">>),
    ok.

greedy_with_rest(<<N/ascii_integer, Rest/binary>>) -> {N, Rest}.

greedy_with_delimiter(_Config) ->
    %% Common delimiter patterns
    {2025, 12, 19} = parse_dashed(<<"2025-12-19">>),
    {10, 30, 45} = parse_colons(<<"10:30:45">>),
    {192, 168, 1, 1} = parse_dots(<<"192.168.1.1">>),
    ok.

parse_dashed(<<Y/ascii_integer, $-, M/ascii_integer, $-, D/ascii_integer>>) ->
    {Y, M, D}.

parse_colons(<<H/ascii_integer, $:, M/ascii_integer, $:, S/ascii_integer>>) ->
    {H, M, S}.

parse_dots(<<A/ascii_integer, $., B/ascii_integer, $., C/ascii_integer, $., D/ascii_integer>>) ->
    {A, B, C, D}.

greedy_at_end(_Config) ->
    %% Greedy at end of binary
    12345 = greedy_end(<<"12345">>),
    1 = greedy_end(<<"1">>),
    999999 = greedy_end(<<"999999">>),
    ok.

greedy_end(<<N/ascii_integer>>) -> N.

greedy_single_digit(_Config) ->
    %% Greedy with single digit
    {5, <<"x">>} = greedy_with_rest(<<"5x">>),
    {0, <<"-">>} = greedy_with_rest(<<"0-">>),
    ok.

greedy_all_digits(_Config) ->
    %% All bytes are digits
    123456789 = greedy_end(<<"123456789">>),
    ok.

%%--------------------------------------------------------------------
%% Practical use cases
%%--------------------------------------------------------------------

parse_iso_date(_Config) ->
    %% ISO 8601 date format: YYYY-MM-DD
    {2025, 12, 7} = iso_date(<<"2025-12-07">>),
    {1999, 1, 1} = iso_date(<<"1999-01-01">>),
    {2000, 6, 15} = iso_date(<<"2000-06-15">>),
    ok.

iso_date(<<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-, Day:2/ascii_integer>>) ->
    {Year, Month, Day}.

parse_iso_datetime(_Config) ->
    %% ISO 8601 datetime: YYYY-MM-DDTHH:MM:SS
    {{2025, 12, 7}, {9, 30, 0}} = iso_datetime(<<"2025-12-07T09:30:00">>),
    {{2000, 1, 1}, {0, 0, 0}} = iso_datetime(<<"2000-01-01T00:00:00">>),
    ok.

iso_datetime(<<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-, Day:2/ascii_integer,
               $T,
               Hour:2/ascii_integer, $:, Min:2/ascii_integer, $:, Sec:2/ascii_integer>>) ->
    {{Year, Month, Day}, {Hour, Min, Sec}}.

parse_http_date(_Config) ->
    %% HTTP date format (simplified): DD Mon YYYY HH:MM:SS
    %% We'll test just the numeric parts
    {7, 2025, 9, 30, 45} = http_date_nums(<<"07 Dec 2025 09:30:45 GMT">>),
    ok.

http_date_nums(<<Day:2/ascii_integer, " ", _Month:3/binary, " ",
                 Year:4/ascii_integer, " ",
                 Hour:2/ascii_integer, ":", Min:2/ascii_integer, ":", Sec:2/ascii_integer,
                 _Rest/binary>>) ->
    {Day, Year, Hour, Min, Sec}.

%%--------------------------------------------------------------------
%% Error cases
%%--------------------------------------------------------------------

error_non_digit(_Config) ->
    %% Non-digit in fixed size should fail
    nomatch = try_fixed_4(<<"202X">>),
    nomatch = try_fixed_4(<<"ABCD">>),
    nomatch = try_fixed_4(<<" 123">>),
    nomatch = try_fixed_2(<<"1a">>),
    ok.

try_fixed_4(Bin) ->
    case Bin of
        <<_:4/ascii_integer>> -> match;
        _ -> nomatch
    end.

try_fixed_2(Bin) ->
    case Bin of
        <<_:2/ascii_integer>> -> match;
        _ -> nomatch
    end.

error_empty(_Config) ->
    %% Empty binary should fail
    nomatch = try_fixed_1(<<>>),
    nomatch = try_greedy(<<>>),
    ok.

try_fixed_1(Bin) ->
    case Bin of
        <<_:1/ascii_integer>> -> match;
        _ -> nomatch
    end.

try_greedy(Bin) ->
    case Bin of
        <<_/ascii_integer>> -> match;
        _ -> nomatch
    end.

error_insufficient_bytes(_Config) ->
    %% Not enough bytes for fixed size
    nomatch = try_fixed_4(<<"123">>),
    nomatch = try_fixed_4(<<"12">>),
    nomatch = try_fixed_4(<<"1">>),
    ok.

error_greedy_no_digits(_Config) ->
    %% Greedy with no leading digits should fail
    nomatch = try_greedy(<<"abc">>),
    nomatch = try_greedy(<<"-123">>),
    nomatch = try_greedy(<<" 5">>),
    ok.

%%--------------------------------------------------------------------
%% Edge cases
%%--------------------------------------------------------------------

edge_zero(_Config) ->
    %% Zero values
    0 = fixed_1(<<"0">>),
    0 = fixed_4(<<"0000">>),
    {0, <<"x">>} = greedy_with_rest(<<"0x">>),
    0 = greedy_end(<<"0">>),
    ok.

edge_large_number(_Config) ->
    %% Large numbers (within small integer range)
    1234567890 = fixed_10(<<"1234567890">>),
    %% Very large greedy
    12345678901234 = greedy_end(<<"12345678901234">>),
    ok.

fixed_10(<<N:10/ascii_integer>>) -> N.

edge_binary_boundaries(_Config) ->
    %% Test at various binary boundaries
    lists:foreach(fun(Size) ->
        Bin = list_to_binary(lists:duplicate(Size, $5)),
        Expected = list_to_integer(lists:duplicate(Size, $5)),
        Expected = parse_n(Bin, Size)
    end, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
    ok.

parse_n(Bin, 1) -> fixed_1(Bin);
parse_n(Bin, 2) -> fixed_2(Bin);
parse_n(Bin, 3) -> fixed_3(Bin);
parse_n(Bin, 4) -> fixed_4(Bin);
parse_n(Bin, N) when N > 4 ->
    %% For larger sizes, use greedy
    greedy_end(Bin).

%%--------------------------------------------------------------------
%% Combined with other types
%%--------------------------------------------------------------------

combined_with_integer(_Config) ->
    %% Mix ascii_integer with regular integer
    {2025, 255} = combined_int(<<$2, $0, $2, $5, 255>>),
    ok.

combined_int(<<Year:4/ascii_integer, Byte:8/integer>>) ->
    {Year, Byte}.

combined_with_binary(_Config) ->
    %% Mix with binary segments
    {42, <<"hello">>} = combined_bin(<<"42hello">>),
    ok.

combined_bin(<<N/ascii_integer, Rest/binary>>) ->
    {N, Rest}.

combined_with_utf8(_Config) ->
    %% Mix with UTF-8
    {123, $€} = combined_utf8(<<"123", 226, 130, 172>>),
    ok.

combined_utf8(<<N/ascii_integer, Char/utf8>>) ->
    {N, Char}.

%%--------------------------------------------------------------------
%% Variable size
%%--------------------------------------------------------------------

variable_size(_Config) ->
    %% Size from variable
    123 = var_size(3, <<"12345">>),
    12 = var_size(2, <<"12345">>),
    1 = var_size(1, <<"12345">>),
    12345 = var_size(5, <<"12345">>),
    ok.

var_size(Size, Bin) ->
    <<N:Size/ascii_integer, _/binary>> = Bin,
    N.

%%--------------------------------------------------------------------
%% Skip tests
%%--------------------------------------------------------------------

skip_fixed(_Config) ->
    %% Skip fixed number of ascii digits
    <<"rest">> = skip_4(<<"1234rest">>),
    <<"xyz">> = skip_2(<<"99xyz">>),
    ok.

skip_4(<<_:4/ascii_integer, Rest/binary>>) -> Rest.
skip_2(<<_:2/ascii_integer, Rest/binary>>) -> Rest.

skip_greedy(_Config) ->
    %% Skip greedy ascii digits
    <<"-rest">> = skip_greedy_fn(<<"12345-rest">>),
    <<"abc">> = skip_greedy_fn(<<"1abc">>),
    ok.

skip_greedy_fn(<<_/ascii_integer, Rest/binary>>) -> Rest.
