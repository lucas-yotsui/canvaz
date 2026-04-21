const std = @import("std");
const ansi = @import("ANSI.zig");
const SizeWatcher = @import("size_watcher.zig");

const Term = @This();

pub const Position = ansi.Position;
pub const Style = ansi.Style;
pub const Capabilities = ansi.Capabilities;

/// Self-descriptive
const BUFFER_SIZE = 4096;

/// Buffered writer to stdout to minimize syscalls
stdout_buffer: [BUFFER_SIZE]u8,
/// Buffered reader from stdin to minimize syscalls
stdin_buffer: [BUFFER_SIZE]u8,

/// This buffer is written to when the user draws something and is copied
/// copied to the render buffer on the call to update.
///
/// NOTE: This buffer must fit all the window's pixels, which means its
/// size must be always at least window_length * window_height
draw_buffer: []Pixel,
/// This buffer stores what's in the terminal window currently
///
/// NOTE: This buffer must fit all the window's pixels, which
/// means its size must be always at least window_length * window_height
render_buffer: []Pixel,

/// This stores the current window state
window: Window,

/// The original terminal configuration at the beggining of the program
original_termios: std.posix.termios,

/// Self-descriptive
allocator: std.mem.Allocator,

/// Self-descriptive
stdout_writer: std.fs.File.Writer,

/// Self-descriptive
stdin_reader: std.fs.File.Reader,

/// Represents the window's state, including the size, position
/// of the cursor and effect applied
pub const Window = struct {
    size: Size,
    cursor: Position,
    style: Style,
    capabilities: ansi.Capabilities,

    pub const Size = struct { length: u16, height: u16 };
};

fn enable_raw_mode(self: *Term) !void {
    self.original_termios = try std.posix.tcgetattr(std.posix.STDIN_FILENO);

    var raw = self.original_termios;

    raw.lflag.ECHO = false; // Don't print typed characters to the screen
    raw.lflag.ICANON = false; // Read byte-by-byte instead of line-by-line
    raw.lflag.ISIG = false; // Prevent Ctrl+C and Ctrl+Z from sending interrupt signals
    raw.lflag.IEXTEN = false; // Disable literal escaping (Ctrl+V)

    raw.iflag.IXON = false; // Disable software flow control (Ctrl+S, Ctrl+Q)
    raw.iflag.ICRNL = false; // Prevent translating carriage returns to newlines (Ctrl+M)

    raw.oflag.OPOST = false; // Disable output processing (like translating \n to \r\n)

    try std.posix.tcsetattr(std.posix.STDIN_FILENO, .FLUSH, raw);
}

/// Represents the smallest unit that can be drawn to the window,
/// which is a single character.
///
/// NOTE: This is not a display pixel, but a terminal pixel. Which
/// is a character (smallest thing you can draw to the terminal).
pub const Pixel = struct {
    symbol: u21,
    style: Style,
};

pub fn init(alloc: std.mem.Allocator) !Term {
    var terminal: Term = .{
        .allocator = alloc,
        .stdout_buffer = .{0} ** BUFFER_SIZE,
        .stdout_writer = undefined,
        .stdin_buffer = .{0} ** BUFFER_SIZE,
        .stdin_reader = undefined,
        .draw_buffer = &.{},
        .render_buffer = &.{},
        .window = .{
            .size = .{ .length = 0, .height = 0 },
            .cursor = .{ .x = 0, .y = 0 },
            .style = .{ .background = .{ .ansi = .BLACK }, .foreground = .{ .ansi = .WHITE } },
            .capabilities = undefined,
        },
        .original_termios = undefined,
    };
    terminal.stdout_writer = std.fs.File.stdout().writer(&terminal.stdout_buffer);
    terminal.stdin_reader = std.fs.File.stdin().reader(&terminal.stdin_buffer);

    try terminal.enable_raw_mode();

    terminal.window.capabilities = try ansi.query_device_attributes(&terminal.stdout_writer.interface, &terminal.stdin_reader.interface);

    if (!terminal.window.capabilities.basic_ansi) {
        std.posix.tcsetattr(std.posix.STDIN_FILENO, .FLUSH, terminal.original_termios) catch {};
        return error.UnsupportedTerminal;
    }

    try ansi.hide_cursor(&terminal.stdout_writer.interface);
    try ansi.enable_mouse_tracking(&terminal.stdout_writer.interface);
    try ansi.open_alternate_buffer(&terminal.stdout_writer.interface);
    try terminal.stdout_writer.interface.flush();

    try terminal.update_size();
    SizeWatcher.init();

    return terminal;
}

pub fn deinit(self: *Term) void {
    SizeWatcher.deinit();

    ansi.reset_style(&self.stdout_writer.interface) catch @panic("Failed to reset the style!! Sorry :(");
    ansi.show_cursor(&self.stdout_writer.interface) catch @panic("Failed to restore the regular cursor!! Sorry :(");
    ansi.disable_mouse_tracking(&self.stdout_writer.interface) catch @panic("Failed to disable the mouse tracking!! Sorry :(");
    ansi.restore_normal_buffer(&self.stdout_writer.interface) catch @panic("Failed to restore the normal screen buffer!! Sorry :(");
    self.stdout_writer.interface.flush() catch @panic("Failed to restore the normal screen buffer!! Sorry :(");

    std.posix.tcsetattr(std.posix.STDIN_FILENO, .FLUSH, self.original_termios) catch @panic("Failed to restore the original terminal config!! Sorry :(");

    self.allocator.free(self.draw_buffer);
    self.allocator.free(self.render_buffer);
}

pub const Event = union(enum) {
    key_press: Key,
    mouse: Mouse,
    resize: Window.Size,

    pub const Key = union(enum) {
        char: u21, // Regular typing (a, B, 1, @, etc.)
        ctrl: Ctrl,
        f: u4,

        up,
        down,
        right,
        left,

        enter,
        escape,
        backspace,
        delete,
        insert,

        home,
        end,
        page_up,
        page_down,

        pub const Ctrl = enum(u8) {
            A = 1,
            B = 2,
            C = 3,
            D = 4,
            E = 5,
            F = 6,
            G = 7,
            H = 8,
            I = 9,
            J = 10,
            K = 11,
            L = 12,
            M = 13,
            N = 14,
            O = 15,
            P = 16,
            Q = 17,
            R = 18,
            S = 19,
            T = 20,
            U = 21,
            V = 22,
            W = 23,
            X = 24,
            Y = 25,
            Z = 26,
        };
    };

    pub const Mouse = struct {
        pos: Position,
        action: Action,

        pub const Action = enum(u4) {
            left_click,
            right_click,
            middle_click,
            scroll_up,
            scroll_down,
            release,
            left_drag,
            right_drag,
            middle_drag,
            hover,
        };
    };
};

pub fn poll_event(self: *Term, options: struct { timeout: ?u32 = null }) ?Event {
    if (SizeWatcher.resize_flag.load(.monotonic)) {
        SizeWatcher.resize_flag.store(false, .monotonic);

        self.update_size() catch return null;

        return Event{ .resize = .{
            .height = self.window.size.height,
            .length = self.window.size.length,
        } };
    }

    var fds = [_]std.posix.pollfd{
        .{
            .fd = std.posix.STDIN_FILENO,
            .events = std.posix.POLL.IN,
            .revents = 0,
        },
    };

    const timeout_ms: i32 = if (options.timeout) |t| @intCast(t) else -1;

    const events_ready = std.posix.poll(&fds, timeout_ms) catch return null;
    if (events_ready <= 0) return null;

    if (fds[0].revents & std.posix.POLL.IN != 0) {
        var buffer: [32]u8 = undefined;
        const bytes_read = std.posix.read(std.posix.STDIN_FILENO, &buffer) catch return null;
        if (bytes_read == 0) return null;

        const input = buffer[0..bytes_read];

        if (input.len == 1) {
            return switch (input[0]) {
                27 => Event{ .key_press = .escape },
                13, 10 => Event{ .key_press = .enter },
                127, 8 => Event{ .key_press = .backspace },
                1...7, 9, 11, 12, 14...26 => Event{ .key_press = .{ .ctrl = @enumFromInt(input[0]) } },
                else => Event{ .key_press = .{ .char = input[0] } },
            };
        }

        if (input.len >= 3 and input[0] == 27 and input[1] == '[') {
            if (input.len == 3) {
                switch (input[2]) {
                    'A' => return Event{ .key_press = .up },
                    'B' => return Event{ .key_press = .down },
                    'C' => return Event{ .key_press = .right },
                    'D' => return Event{ .key_press = .left },
                    'H' => return Event{ .key_press = .home },
                    'F' => return Event{ .key_press = .end },
                    else => {},
                }
            }

            if (input.len == 4 and input[3] == '~') {
                switch (input[2]) {
                    '1', '7' => return Event{ .key_press = .home },
                    '2' => return Event{ .key_press = .insert },
                    '3' => return Event{ .key_press = .delete },
                    '4', '8' => return Event{ .key_press = .end },
                    '5' => return Event{ .key_press = .page_up },
                    '6' => return Event{ .key_press = .page_down },
                    else => {},
                }
            }

            if (input[2] == '<') {
                const is_press = input[input.len - 1] == 'M';
                const inner = input[3 .. input.len - 1];

                var it = std.mem.splitScalar(u8, inner, ';');
                const b_str = it.next() orelse return null;
                const x_str = it.next() orelse return null;
                const y_str = it.next() orelse return null;

                const b = std.fmt.parseInt(u32, b_str, 10) catch return null;
                const x = std.fmt.parseInt(u16, x_str, 10) catch return null;
                const y = std.fmt.parseInt(u16, y_str, 10) catch return null;

                const action: Event.Mouse.Action = if (!is_press)
                    .release
                else switch (b) {
                    0 => .left_click,
                    1 => .middle_click,
                    2 => .right_click,
                    32 => .left_drag,
                    33 => .middle_drag,
                    34 => .right_drag,
                    35 => .hover,
                    64 => .scroll_up,
                    65 => .scroll_down,
                    else => return null,
                };

                return Event{ .mouse = .{
                    .pos = .{ .x = x - 1, .y = y - 1 },
                    .action = action,
                } };
            }
        }

        if (input.len == 3 and input[0] == 27 and input[1] == 'O') {
            switch (input[2]) {
                'H' => return Event{ .key_press = .home },
                'F' => return Event{ .key_press = .end },
                else => {},
            }
        }
    }
    return null;
}

pub const Drawable = struct { pixel: Pixel, pos: Position };
pub fn draw(self: *Term, content: []const Drawable) void {
    for (content) |elem| {
        if (elem.pos.x >= self.window.size.length or elem.pos.y >= self.window.size.height) continue;

        const resolved_position = (elem.pos.y * self.window.size.length) + elem.pos.x;
        self.draw_buffer[resolved_position] = elem.pixel;
    }
}

/// Parses a format string at compile-time to generate a strongly-typed
/// options struct containing a field for every unique tag.
fn PrintOptions(comptime text: []const u8) type {
    comptime {
        const MAX_TAGS = std.mem.count(u8, text, "{");
        var tags: [MAX_TAGS][:0]const u8 = undefined;
        var tag_count: usize = 0;

        var i: usize = 0;
        while (i < text.len) : (i += 1) {
            if (text[i] == '{') {
                if (i + 1 < text.len and text[i + 1] == '{') {
                    i += 2;
                    continue;
                }

                if (std.mem.indexOfScalarPos(u8, text, i, '}')) |end_idx| {
                    const tag = text[i + 1 .. end_idx];

                    const exists = for (tags[0..tag_count]) |existing| {
                        if (std.mem.eql(u8, existing, tag))
                            break true;
                    } else false;

                    if (!exists) {
                        tags[tag_count] = std.fmt.comptimePrint("{s}", .{tag});
                        tag_count += 1;
                    }

                    i = end_idx + 1;
                    continue;
                }
            }
        }

        const final_count = tag_count;
        var fields: [final_count]std.builtin.Type.StructField = undefined;

        for (tags[0..final_count], 0..) |tag, idx| {
            fields[idx] = std.builtin.Type.StructField{
                .name = tag,
                .type = Style,
                .default_value_ptr = null,
                .is_comptime = false,
                .alignment = @alignOf(Style),
            };
        }

        return @Type(.{ .@"struct" = .{
            .layout = .auto,
            .fields = &fields,
            .decls = &.{},
            .is_tuple = false,
        } });
    }
}

/// Writes a string to the terminal grid at the specified position.
/// Uses strongly-typed struct automatically generated from the format string
/// Example: `term.print("{hot}Warning!{hot}", .{ .hot = Term.Style{ .bold = true } }, pos)`
pub fn print(self: *Term, comptime text: []const u8, options: PrintOptions(text), pos: Position) void {
    const OptsT = PrintOptions(text);
    const num_fields = std.meta.fields(OptsT).len;

    var current_style: Style = .{};
    var active_tags = std.bit_set.IntegerBitSet(num_fields).initEmpty();

    var current_pos = pos;
    var i: usize = 0;

    while (i < text.len) {
        if (text[i] == '{') {
            // Check for escaped '{'
            if (i + 1 < text.len and text[i + 1] == '{') {
                const symbol = '{';
                if (current_pos.x < self.window.size.length and current_pos.y < self.window.size.height) {
                    const resolved_position = (current_pos.y * self.window.size.length) + current_pos.x;
                    self.draw_buffer[resolved_position] = .{ .symbol = symbol, .style = current_style };
                }
                current_pos.x += 1;
                i += 2;
                continue;
            }

            // Look for the closing bracket to parse the tag
            if (std.mem.indexOfScalarPos(u8, text, i, '}')) |end_idx| {
                const tag = text[i + 1 .. end_idx];

                if (num_fields > 0) {
                    // 1. Toggle the bit representing this tag
                    inline for (std.meta.fields(OptsT), 0..) |field, field_idx|
                        if (std.mem.eql(u8, tag, field.name))
                            active_tags.toggle(field_idx);

                    // 2. Rebuild the current style from the default, applying all currently active tags
                    current_style = .{};
                    inline for (std.meta.fields(OptsT), 0..) |field, field_idx| {
                        if (active_tags.isSet(field_idx)) {
                            const opt_style = @field(options, field.name);
                            const default_style = Style{};

                            inline for (std.meta.fields(Style)) |style_field| {
                                const opt_val = @field(opt_style, style_field.name);
                                const default_val = @field(default_style, style_field.name);

                                if (!std.meta.eql(opt_val, default_val))
                                    @field(current_style, style_field.name) = opt_val;
                            }
                        }
                    }
                }

                i = end_idx + 1;
                continue;
            }
        }

        // Handle newlines by resetting X and incrementing Y
        if (text[i] == '\n') {
            current_pos.y += 1;
            current_pos.x = pos.x; // Return to the starting X coordinate of the print call
            i += 1;
            continue;
        }

        // Decode UTF-8 character or fallback to ASCII
        const char_len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
        const symbol = if (char_len == 1) text[i] else std.unicode.utf8Decode(text[i .. i + char_len]) catch '?';

        // Draw if within bounds
        if (current_pos.x < self.window.size.length and current_pos.y < self.window.size.height) {
            const resolved_position = (current_pos.y * self.window.size.length) + current_pos.x;
            self.draw_buffer[resolved_position] = .{ .symbol = symbol, .style = current_style };
        }

        current_pos.x += 1;
        i += char_len;
    }
}

fn style_diff(window_style: Style, pixel_style: Style) Style {
    return .{
        .background = if (!std.meta.eql(pixel_style.background, window_style.background)) pixel_style.background else null,
        .foreground = if (!std.meta.eql(pixel_style.foreground, window_style.foreground)) pixel_style.foreground else null,
        .bold = if (pixel_style.bold != window_style.bold) pixel_style.bold else null,
        .dim = if (pixel_style.dim != window_style.dim) pixel_style.dim else null,
        .italic = if (pixel_style.italic != window_style.italic) pixel_style.italic else null,
        .underline = if (pixel_style.underline != window_style.underline) pixel_style.underline else null,
        .reverse = if (pixel_style.reverse != window_style.reverse) pixel_style.reverse else null,
        .strikethrough = if (pixel_style.strikethrough != window_style.strikethrough) pixel_style.strikethrough else null,
    };
}

pub fn render(self: *Term) !void {
    const stdout: *std.io.Writer = &self.stdout_writer.interface;

    for (self.draw_buffer[0..], self.render_buffer[0..], 0..) |drawn_char, rendered_char, i| {
        if (!std.meta.eql(drawn_char, rendered_char)) {
            // Put the cursor in the appropriate place
            const pixel_x = @as(u16, @intCast(i % self.window.size.length));
            const pixel_y = @as(u16, @intCast(i / self.window.size.length));

            if (pixel_x != self.window.cursor.x or pixel_y != self.window.cursor.y)
                try ansi.move_cursor(stdout, .{ .x = pixel_x, .y = pixel_y });

            // Render the character
            try ansi.set_style(&self.stdout_writer.interface, style_diff(self.window.style, drawn_char.style));

            var encoded: [4]u8 = undefined;
            const bytes = try std.unicode.utf8Encode(drawn_char.symbol, &encoded);
            try stdout.writeAll(encoded[0..bytes]);

            // Update the render buffer
            self.render_buffer[i] = drawn_char;

            // Update the window state
            self.window.style = drawn_char.style;
            self.window.cursor.x += 1;
            if (self.window.cursor.x == self.window.size.length) {
                self.window.cursor.x = 0;
                self.window.cursor.y += 1;

                if (self.window.cursor.y == self.window.size.height) {
                    @branchHint(.cold);
                    self.window.cursor.y = 0;
                }
            }
        }
    }

    try stdout.flush();
}

pub fn update_size(self: *Term) !void {
    var size: std.posix.winsize = undefined;

    const err = std.posix.system.ioctl(
        std.posix.STDOUT_FILENO,
        std.posix.T.IOCGWINSZ,
        @intFromPtr(&size),
    );

    if (std.posix.errno(err) != .SUCCESS) return error.ioctlFailed;
    if (size.col == self.window.size.length and size.row == self.window.size.height) return;

    var new_draw = try self.allocator.alloc(Pixel, size.col * size.row);
    var new_render = try self.allocator.alloc(Pixel, size.col * size.row);

    @memset(new_draw, Pixel{ .symbol = ' ', .style = .{} });
    @memset(new_render, Pixel{ .symbol = ' ', .style = .{} });

    //copy old buffer to the proper positions
    const copy_length = @min(self.window.size.length, size.col);
    const copy_height = @min(self.window.size.height, size.row);

    var y: u16 = 0;
    while (y < copy_height) : (y += 1) {
        const new_start = @as(usize, y) * size.col;
        const old_start = @as(usize, y) * self.window.size.length;

        @memcpy(new_draw[new_start .. new_start + copy_length], self.draw_buffer[old_start .. old_start + copy_length]);
        @memcpy(new_render[new_start .. new_start + copy_length], self.render_buffer[old_start .. old_start + copy_length]);
    }

    if (self.window.size.height * self.window.size.length > 0) {
        @branchHint(.likely);
        self.allocator.free(self.draw_buffer);
        self.allocator.free(self.render_buffer);
    }

    self.draw_buffer = new_draw;
    self.render_buffer = new_render;

    self.window.size = .{ .length = size.col, .height = size.row };
}

/// Sets the shape of the terminal cursor
pub fn set_cursor_shape(self: *Term, shape: ansi.Codes.Cursor.Shape) !void {
    try ansi.set_cursor_shape(&self.stdout_writer.interface, shape);
}

/// Sets a tab stop at the current cursor column
pub fn set_tab_stop(self: *Term) !void {
    try ansi.set_tab_stop(&self.stdout_writer.interface);
}

/// Clears the tab stop at the current cursor column
pub fn clear_tab_stop(self: *Term) !void {
    try ansi.clear_tab_stop(&self.stdout_writer.interface);
}

/// Clears all tab stops in the terminal
pub fn clear_all_tab_stops(self: *Term) !void {
    try ansi.clear_all_tab_stops(&self.stdout_writer.interface);
}

/// Restricts the scrolling region to the specified top and bottom margins
pub fn set_scrolling_margins(self: *Term, top: u16, bottom: u16) !void {
    try ansi.set_scrolling_margins(&self.stdout_writer.interface, top, bottom);
}

/// Scrolls the viewport up by the specified number of lines
pub fn scroll_up(self: *Term, lines: u16) !void {
    try ansi.scroll_up(&self.stdout_writer.interface, lines);
}

/// Scrolls the viewport down by the specified number of lines
pub fn scroll_down(self: *Term, lines: u16) !void {
    try ansi.scroll_down(&self.stdout_writer.interface, lines);
}

/// Inserts blank lines at the cursor, pushing existing lines down
pub fn insert_lines(self: *Term, lines: u16) !void {
    try ansi.insert_lines(&self.stdout_writer.interface, lines);
}

/// Deletes lines at the cursor, pulling the lines below it upward
pub fn delete_lines(self: *Term, lines: u16) !void {
    try ansi.delete_lines(&self.stdout_writer.interface, lines);
}

/// Clears the screen based on the specified ClearMode
pub fn clear_screen(self: *Term, mode: ansi.ClearMode) !void {
    try ansi.clear_screen(&self.stdout_writer.interface, mode);
}

/// Clears the current line based on the specified ClearMode
pub fn clear_line(self: *Term, mode: ansi.ClearMode) !void {
    try ansi.clear_line(&self.stdout_writer.interface, mode);
}

/// Enables the alternate character set (for legacy line drawing)
pub fn enable_alt_charset(self: *Term) !void {
    try ansi.enable_alt_charset(&self.stdout_writer.interface);
}

/// Disables the alternate character set
pub fn disable_alt_charset(self: *Term) !void {
    try ansi.disable_alt_charset(&self.stdout_writer.interface);
}

/// Sets the terminal window title
pub fn set_window_title(self: *Term, title: []const u8) !void {
    try ansi.set_window_title(&self.stdout_writer.interface, title);
}

/// Creates a clickable HTML-style hyperlink in the terminal
pub fn create_hyperlink(self: *Term, text: []const u8, url: []const u8) !void {
    try ansi.create_hyperlink(&self.stdout_writer.interface, text, url);
}

/// Copies text directly to the user's system clipboard using OSC 52
pub fn copy_to_clipboard(self: *Term, base64_text: []const u8) !void {
    try ansi.copy_to_clipboard(&self.stdout_writer.interface, base64_text);
}

/// Actively queries the terminal for its cursor position
pub fn query_cursor_position(self: *Term) !Position {
    return try ansi.query_cursor_position(&self.stdout_writer.interface, &self.stdin_reader);
}

/// Handshake: Queries the terminal for its Device Attributes (VT Level & hardware extensions)
pub fn query_terminal_capabilities(self: *Term) !Capabilities {
    return try ansi.query_device_attributes(&self.stdout_writer.interface, &self.stdin_reader);
}

/// Handshake: Queries the terminal for its background color to determine Light/Dark theme or exact RGB
pub fn get_theme_background(self: *Term) !?Style.Color {
    return try ansi.query_theme_background(&self.stdout_writer.interface, &self.stdin_reader);
}
