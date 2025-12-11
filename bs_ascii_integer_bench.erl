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
%% Benchmarks for ascii_integer binary type.
%%
%% This benchmark compares:
%% 1. Original stdlib implementations using binary_to_integer/1
%% 2. New implementations using ascii_integer bit syntax
%%
%% Based on actual code from:
%% - calendar:rfc3339_to_system_time_bin/2
%% - erl_tar PAX header parsing
%%
%% Usage:
%%   c(bs_ascii_integer_bench).
%%   bs_ascii_integer_bench:run().
%%   bs_ascii_integer_bench:run(100000).  % Custom iteration count
%%

-module(bs_ascii_integer_bench).

-export([run/0, run/1]).
-export([
    bench_rfc3339_bin/1,
    bench_rfc3339_list/1,
    bench_variable_length/1,
    bench_ip_address/1,
    bench_construction/1
]).

-define(DEFAULT_ITERATIONS, 100000).

run() ->
    run(?DEFAULT_ITERATIONS).

run(N) ->
    io:format("~n=== ASCII Integer Benchmarks (N=~p) ===~n~n", [N]),
    io:format("Comparing original stdlib implementations vs ascii_integer syntax~n~n", []),

    Benchmarks = [
        {"calendar:rfc3339 (binary)", fun bench_rfc3339_bin/1},
        {"calendar:rfc3339 (list)", fun bench_rfc3339_list/1},
        {"Variable length integer", fun bench_variable_length/1},
        {"IP Address (greedy)", fun bench_ip_address/1},
        {"Date Construction", fun bench_construction/1}
    ],

    Results = [{Name, run_benchmark(Fun, N)} || {Name, Fun} <- Benchmarks],

    io:format("~n=== Summary ===~n~n"),
    io:format("~-30s ~15s ~15s ~10s~n",
              ["Benchmark", "ascii_integer", "binary_to_int", "Speedup"]),
    io:format("~s~n", [lists:duplicate(75, $-)]),

    lists:foreach(fun({Name, {TimeNew, TimeOld}}) ->
        Speedup = TimeOld / max(TimeNew, 0.001),
        io:format("~-30s ~12.2f μs ~12.2f μs ~7.2fx~n",
                  [Name, TimeNew, TimeOld, Speedup])
    end, Results),

    io:format("~n"),
    ok.

run_benchmark(Fun, N) ->
    %% Warm up
    _ = Fun(1000),

    %% Run benchmark
    Fun(N).

%%====================================================================
%% calendar:rfc3339_to_system_time_bin/2 - Binary input
%%
%% Original from lib/stdlib/src/calendar.erl:
%% rfc3339_to_system_time_bin(
%%     <<Year0:4/binary, $-, Month0:2/binary, $-, Day0:2/binary, _T,
%%       Hour0:2/binary, $:, Min0:2/binary, $:, Sec0:2/binary, TimeStr/binary>>, Options) ->
%%     Hour = binary_to_integer(Hour0),
%%     Min = binary_to_integer(Min0),
%%     Sec = binary_to_integer(Sec0),
%%     Year = binary_to_integer(Year0),
%%     Month = binary_to_integer(Month0),
%%     Day = binary_to_integer(Day0),
%%     ...
%%====================================================================

bench_rfc3339_bin(N) ->
    Timestamp = <<"2025-12-11T09:30:45Z">>,

    TimeNew = measure(fun() -> rfc3339_bin_new(Timestamp) end, N),
    TimeOld = measure(fun() -> rfc3339_bin_old(Timestamp) end, N),

    verify_equal(rfc3339_bin_new(Timestamp),
                 rfc3339_bin_old(Timestamp), "RFC3339 Binary"),

    {TimeNew, TimeOld}.

%% New: using ascii_integer
rfc3339_bin_new(<<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-, Day:2/ascii_integer, _T,
                  Hour:2/ascii_integer, $:, Min:2/ascii_integer, $:, Sec:2/ascii_integer,
                  _Rest/binary>>) ->
    {{Year, Month, Day}, {Hour, Min, Sec}}.

%% Old: Original implementation from calendar.erl using binary_to_integer/1
rfc3339_bin_old(<<Year0:4/binary, $-, Month0:2/binary, $-, Day0:2/binary, _T,
                  Hour0:2/binary, $:, Min0:2/binary, $:, Sec0:2/binary,
                  _Rest/binary>>) ->
    Hour = binary_to_integer(Hour0),
    Min = binary_to_integer(Min0),
    Sec = binary_to_integer(Sec0),
    Year = binary_to_integer(Year0),
    Month = binary_to_integer(Month0),
    Day = binary_to_integer(Day0),
    {{Year, Month, Day}, {Hour, Min, Sec}}.

%%====================================================================
%% calendar:rfc3339_to_system_time_list/2 - List input
%%
%% Original from lib/stdlib/src/calendar.erl:
%% rfc3339_to_system_time_list(
%%     [Y1, Y2, Y3, Y4, $-, Mon1, Mon2, $-, D1, D2, _T,
%%      H1, H2, $:, Min1, Min2, $:, S1, S2 | TimeStr], Options) ->
%%     Hour = list_to_integer([H1, H2]),
%%     Min = list_to_integer([Min1, Min2]),
%%     Sec = list_to_integer([S1, S2]),
%%     Year = list_to_integer([Y1, Y2, Y3, Y4]),
%%     Month = list_to_integer([Mon1, Mon2]),
%%     Day = list_to_integer([D1, D2]),
%%     ...
%%====================================================================

bench_rfc3339_list(N) ->
    Timestamp = "2025-12-11T09:30:45Z",

    TimeNew = measure(fun() -> rfc3339_list_new(Timestamp) end, N),
    TimeOld = measure(fun() -> rfc3339_list_old(Timestamp) end, N),

    verify_equal(rfc3339_list_new(Timestamp),
                 rfc3339_list_old(Timestamp), "RFC3339 List"),

    {TimeNew, TimeOld}.

%% New: convert to binary and use ascii_integer
rfc3339_list_new(List) ->
    rfc3339_bin_new(list_to_binary(List)).

%% Old: Original implementation from calendar.erl using list_to_integer/1
rfc3339_list_old([Y1, Y2, Y3, Y4, $-, Mon1, Mon2, $-, D1, D2, _T,
                  H1, H2, $:, Min1, Min2, $:, S1, S2 | _TimeStr]) ->
    Hour = list_to_integer([H1, H2]),
    Min = list_to_integer([Min1, Min2]),
    Sec = list_to_integer([S1, S2]),
    Year = list_to_integer([Y1, Y2, Y3, Y4]),
    Month = list_to_integer([Mon1, Mon2]),
    Day = list_to_integer([D1, D2]),
    {{Year, Month, Day}, {Hour, Min, Sec}}.

%%====================================================================
%% Variable-length integer parsing (greedy mode)
%%
%% This tests the greedy ascii_integer mode which is useful for
%% parsing variable-length integer fields. Examples include:
%% - erl_tar PAX headers (uid, gid, size)
%% - HTTP Content-Length headers
%% - CSV numeric fields
%%
%% The key difference from binary_to_integer/1 is that ascii_integer
%% can parse directly from a larger binary without pre-extraction.
%%====================================================================

bench_variable_length(N) ->
    %% Simulate parsing integers from a larger record
    Data = <<"12345-rest">>,

    TimeNew = measure(fun() -> parse_var_new(Data) end, N),
    TimeOld = measure(fun() -> parse_var_old(Data) end, N),

    verify_equal(parse_var_new(Data), parse_var_old(Data), "Variable length"),

    {TimeNew, TimeOld}.

%% New: using ascii_integer greedy mode
parse_var_new(<<Num/ascii_integer, $-, Rest/binary>>) ->
    {Num, Rest}.

%% Old: using binary:split and binary_to_integer
parse_var_old(Bin) ->
    [NumBin, Rest] = binary:split(Bin, <<$->>),
    {binary_to_integer(NumBin), Rest}.

%%====================================================================
%% IP Address Parsing - Greedy mode example
%%
%% This is a common use case for variable-length integer fields
%% separated by delimiters.
%%====================================================================

bench_ip_address(N) ->
    IP = <<"192.168.1.100">>,

    TimeNew = measure(fun() -> parse_ip_new(IP) end, N),
    TimeOld = measure(fun() -> parse_ip_old(IP) end, N),

    verify_equal(parse_ip_new(IP), parse_ip_old(IP), "IP Address"),

    {TimeNew, TimeOld}.

%% New: using ascii_integer greedy mode
parse_ip_new(<<A/ascii_integer, $., B/ascii_integer, $.,
               C/ascii_integer, $., D/ascii_integer>>) ->
    {A, B, C, D}.

%% Old: using binary:split and binary_to_integer
parse_ip_old(Bin) ->
    [A, B, C, D] = binary:split(Bin, <<$.>>, [global]),
    {binary_to_integer(A), binary_to_integer(B),
     binary_to_integer(C), binary_to_integer(D)}.

%%====================================================================
%% Integer Construction - Building formatted RFC3339 strings
%%
%% Compares ascii_integer construction vs calendar:system_time_to_rfc3339/2
%%====================================================================

bench_construction(N) ->
    %% Use a fixed system time for consistent comparison
    %% 1733912345 = 2024-12-11T09:19:05Z
    SystemTime = 1733912345,

    TimeNew = measure(fun() -> construct_rfc3339_new(SystemTime) end, N),
    TimeOld = measure(fun() -> construct_rfc3339_old(SystemTime) end, N),

    verify_equal(construct_rfc3339_new(SystemTime),
                 construct_rfc3339_old(SystemTime),
                 "Construction"),

    {TimeNew, TimeOld}.

%% New: using ascii_integer for construction
construct_rfc3339_new(SystemTime) ->
    {{Year, Month, Day}, {Hour, Min, Sec}} =
        calendar:system_time_to_universal_time(SystemTime, second),
    <<Year:4/ascii_integer, $-, Month:2/ascii_integer, $-, Day:2/ascii_integer,
      $T, Hour:2/ascii_integer, $:, Min:2/ascii_integer, $:, Sec:2/ascii_integer, $Z>>.

%% Old: using calendar:system_time_to_rfc3339/2 from stdlib
construct_rfc3339_old(SystemTime) ->
    calendar:system_time_to_rfc3339(SystemTime, [{offset, "Z"}, {return, binary}]).

%%====================================================================
%% Helpers
%%====================================================================

measure(Fun, N) ->
    {Time, _} = timer:tc(fun() -> repeat(Fun, N) end),
    Time / N.  % Return microseconds per iteration

repeat(_Fun, 0) -> ok;
repeat(Fun, N) ->
    _ = Fun(),
    repeat(Fun, N - 1).

verify_equal(A, A, _Name) -> ok;
verify_equal(A, B, Name) ->
    io:format("WARNING: ~s mismatch: ~p vs ~p~n", [Name, A, B]).
