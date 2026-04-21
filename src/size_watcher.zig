const std = @import("std");
const os = @import("builtin").os.tag;

const SizeWatcher = @This();

/// Global flag for signaling resize events
pub var resize_flag = std.atomic.Value(bool).init(false);

/// This is the signal handler for SIGWINCH, which serves simply to fold this signal
/// notification into the poll_event loop in the terminal.zig struct
///
/// NOTE: We ignore any failure to the pipe, as it most likely means that it's full
/// and we're losing some events, which is fine honestly
fn window_changed(_: c_int) callconv(.c) void {
    resize_flag.store(true, .monotonic);
}

pub fn init() void {
    switch (os) {
        .wasi => @compileError("WASI is not supported! [ Sorry I don't know a thing about WASI :( ]"),
        .freestanding => @compileError("Where's the terminal to render to if you don't have an OS?"), // No OS = no signals, no terminal, no nothing

        // TODO: Figure out how to handle this
        .windows => @compileError("Windows is dumb and handles resizes differently. I'll figure this out sometime, but not yet"),

        // Basically every other OS is POSIX compliant and therefore has SIGWINCH
        else => {
            var action: std.posix.Sigaction = .{
                .handler = .{ .handler = window_changed },
                .mask = std.posix.sigemptyset(),
                .flags = std.posix.SA.RESTART,
            };
            std.posix.sigaction(std.posix.SIG.WINCH, &action, null);
        },
    }
}

pub fn deinit() void {
    switch (os) {
        .wasi => @compileError("WASI is not supported! [ Sorry I don't know a thing about WASI :( ]"),
        .freestanding => @compileError("Where's the terminal to render to if you don't have an OS?"), // No OS = no signals, no terminal, no nothing

        // TODO: Figure out how to handle this
        .windows => @compileError("Windows is dumb and handles resizes differently. I'll figure this out sometime, but not yet"),
        else => {},
    }
}
