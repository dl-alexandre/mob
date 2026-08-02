const std = @import("std");

pub const generation_length = 22;
pub const max_timing_ms = 2_147_483_647.0;
pub const cycles = [_][]const u8{ "cold", "reconnect", "origin_switch" };
pub const stages = [_][]const u8{
    "app_start",
    "profile_restored",
    "dns_resolved",
    "dependencies_ready",
    "client_started",
    "database_ready",
    "root_started",
    "connect_requested",
    "tcp_connect_started",
    "tcp_connected",
    "transport_connected",
    "mobile_join_replied",
    "snapshot_received",
    "snapshot_accepted",
    "snapshot_rejected",
    "first_cards_render_ready",
    "no_configuration",
    "disconnected",
};
pub const outcomes = [_][]const u8{ "started", "succeeded", "failed", "skipped" };
pub const reason_codes = [_][]const u8{
    "none",
    "no_configuration",
    "transport_disconnected",
    "dns_resolved",
    "dns_ip_literal",
    "dns_invalid_url",
    "dns_resolution_failed",
    "invalid_payload",
    "transport_not_ready",
    "connection_generation_mismatch",
    "connection_cycle_mismatch",
    "invalid_snapshot_version",
    "invalid_origin",
    "unknown_origin",
    "origin_mismatch",
    "state_unavailable",
    "snapshot_version_regression",
};

pub fn validGeneration(value: []const u8) bool {
    if (value.len != generation_length) return false;
    for (value) |byte| {
        if (!std.ascii.isAlphanumeric(byte) and byte != '_' and byte != '-') return false;
    }
    const last = value[generation_length - 1];
    return last == 'A' or last == 'Q' or last == 'g' or last == 'w';
}

pub fn allowedAtom(value: []const u8, allowlist: []const []const u8) bool {
    for (allowlist) |allowed| {
        if (std.mem.eql(u8, value, allowed)) return true;
    }
    return false;
}

pub fn validTiming(value: f64) bool {
    return std.math.isFinite(value) and value >= 0 and value <= max_timing_ms;
}

test "canonical 16-byte generation ids only" {
    try std.testing.expect(validGeneration("AAAAAAAAAAAAAAAAAAAAAA"));
    try std.testing.expect(validGeneration("_____________________w"));
    try std.testing.expect(!validGeneration("AAAAAAAAAAAAAAAAAAAAA"));
    try std.testing.expect(!validGeneration("AAAAAAAAAAAAAAAAAAAAAAA"));
    try std.testing.expect(!validGeneration("AAAAAAAAAAAAAAAAAAAAA="));
    try std.testing.expect(!validGeneration("AAAAAAAAAAAAAAAAAAAAAB"));
}

test "atoms are exact allowlist members" {
    try std.testing.expect(allowedAtom("cold", &cycles));
    try std.testing.expect(allowedAtom("tcp_connect_started", &stages));
    try std.testing.expect(allowedAtom("tcp_connected", &stages));
    try std.testing.expect(allowedAtom("snapshot_accepted", &stages));
    try std.testing.expect(allowedAtom("succeeded", &outcomes));
    try std.testing.expect(allowedAtom("snapshot_version_regression", &reason_codes));
    try std.testing.expect(!allowedAtom("Cold", &cycles));
    try std.testing.expect(!allowedAtom("arbitrary_text", &reason_codes));
}

test "timings are finite nonnegative and bounded" {
    try std.testing.expect(validTiming(0));
    try std.testing.expect(validTiming(max_timing_ms));
    try std.testing.expect(!validTiming(-0.001));
    try std.testing.expect(!validTiming(max_timing_ms + 1));
    try std.testing.expect(!validTiming(std.math.inf(f64)));
    try std.testing.expect(!validTiming(-std.math.inf(f64)));
    try std.testing.expect(!validTiming(std.math.nan(f64)));
}
