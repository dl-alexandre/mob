defmodule Mob.MobileFeedStageLogTest do
  use ExUnit.Case, async: true

  @ios_path Path.expand("../../ios/mob_nif.m", __DIR__)
  @android_path Path.expand("../../android/jni/mob_nif.zig", __DIR__)
  @android_schema_path Path.expand("../../android/jni/mobile_feed_stage_schema.zig", __DIR__)

  @cycles ~w(cold reconnect origin_switch)
  @stages ~w(
    app_start
    profile_restored
    dns_resolved
    dependencies_ready
    client_started
    database_ready
    root_started
    connect_requested
    tcp_connect_started
    tcp_connected
    transport_connected
    mobile_join_replied
    snapshot_received
    snapshot_accepted
    snapshot_rejected
    first_cards_render_ready
    no_configuration
    disconnected
  )
  @outcomes ~w(started succeeded failed skipped)
  @reason_codes ~w(
    none
    no_configuration
    transport_disconnected
    dns_resolved
    dns_ip_literal
    dns_invalid_url
    dns_resolution_failed
    invalid_payload
    transport_not_ready
    connection_generation_mismatch
    connection_cycle_mismatch
    invalid_snapshot_version
    invalid_origin
    unknown_origin
    origin_mismatch
    state_unavailable
    snapshot_version_regression
  )

  setup_all do
    {:ok,
     ios: File.read!(@ios_path),
     android: File.read!(@android_path),
     android_schema: File.read!(@android_schema_path)}
  end

  test "both native NIF tables expose the exact seven-argument function", context do
    assert context.ios =~
             ~s({"log_mobile_feed_stage", 7, nif_log_mobile_feed_stage, 0})

    assert context.android =~
             ~s(.{ .name = "log_mobile_feed_stage", .arity = 7, .fptr = nif_log_mobile_feed_stage, .flags = 0 })
  end

  test "iOS emits one static public-only schema and leaves generic logging private", context do
    dedicated =
      between(
        context.ios,
        "static ERL_NIF_TERM nif_log_mobile_feed_stage",
        "// ── NIF: set_transition/1"
      )

    log_call = between(dedicated, "os_log_with_type(", ");")
    format = log_call |> quoted_strings() |> Enum.join()

    assert format ==
             "mobile_feed_stage connection_generation=%{public}s cycle=%{public}s " <>
               "stage=%{public}s duration_ms=%{public}.3f elapsed_ms=%{public}.3f " <>
               "outcome=%{public}s reason_code=%{public}s"

    assert count(context.ios, "%{public}") == 7
    refute log_call =~ "argv["

    generic = between(context.ios, "static ERL_NIF_TERM nif_log2", "// `NSLog` redacts")
    assert generic =~ ~s|NSLog(@"[%s] %s", level, buf)|
    refute generic =~ "os_log"
    refute generic =~ "%{public}"
  end

  test "Android emits the same bounded field order with a static format", context do
    dedicated =
      between(
        context.android,
        "export fn nif_log_mobile_feed_stage",
        "fn mobileFeedGeneration"
      )

    log_call = between(dedicated, "_ = jni.__android_log_print(", ");")
    assert quoted_strings(log_call) == [android_format()]
    refute log_call =~ "argv["
  end

  test "native allowlists match exactly", context do
    assert ios_values(context.ios, "mobile_feed_cycles") == @cycles
    assert ios_values(context.ios, "mobile_feed_stages") == @stages
    assert ios_values(context.ios, "mobile_feed_outcomes") == @outcomes
    assert ios_values(context.ios, "mobile_feed_reason_codes") == @reason_codes

    assert zig_values(context.android_schema, "cycles") == @cycles
    assert zig_values(context.android_schema, "stages") == @stages
    assert zig_values(context.android_schema, "outcomes") == @outcomes
    assert zig_values(context.android_schema, "reason_codes") == @reason_codes
  end

  test "both paths reject before logging and enforce canonical ids and bounded timings",
       context do
    ios_validation =
      between(
        context.ios,
        "static int mobile_feed_generation",
        "// ── NIF: set_transition/1"
      )

    assert ios_validation =~ "binary.size != MOBILE_FEED_GENERATION_LENGTH"
    assert ios_validation =~ "last == 'A' || last == 'Q' || last == 'g' || last == 'w'"
    assert ios_validation =~ "isfinite(*out)"
    assert ios_validation =~ "*out <= MOBILE_FEED_MAX_TIMING_MS"
    assert ios_validation =~ "duration_ms > elapsed_ms"

    assert position(ios_validation, "return enif_make_badarg(env)") <
             position(ios_validation, "os_log_with_type(")

    android_validation =
      between(
        context.android,
        "export fn nif_log_mobile_feed_stage",
        "// ── NIF: resolve_ipv4/1"
      )

    assert android_validation =~ "mobile_feed_stage.validGeneration(value)"
    assert android_validation =~ "mobile_feed_stage.validTiming(value)"
    assert android_validation =~ "duration_ms > elapsed_ms"

    assert position(android_validation, "return erts.badarg(env)") <
             position(android_validation, "__android_log_print(")
  end

  defp android_format do
    "mobile_feed_stage connection_generation=%s cycle=%s stage=%s " <>
      "duration_ms=%.3f elapsed_ms=%.3f outcome=%s reason_code=%s"
  end

  defp ios_values(source, name) do
    source
    |> between("static const char *const #{name}[] = {", "};")
    |> quoted_strings()
  end

  defp zig_values(source, name) do
    source
    |> between("pub const #{name} = [_][]const u8{", "};")
    |> quoted_strings()
  end

  defp quoted_strings(source) do
    Regex.scan(Regex.compile!("\"([a-zA-Z0-9_=%{} .-]+)\""), source, capture: :all_but_first)
    |> List.flatten()
  end

  defp between(source, left, right) do
    [_, tail] = String.split(source, left, parts: 2)
    [body, _] = String.split(tail, right, parts: 2)
    body
  end

  defp count(source, value), do: source |> :binary.matches(value) |> length()

  defp position(source, value) do
    {position, _length} = :binary.match(source, value)
    position
  end
end
