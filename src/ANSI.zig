//! ANSI.zig
//! Contains building blocks for ANSI Control Sequence Introducer (CSI),
//! Operating System Command (OSC), and Device Control String (DCS) commands.

const std = @import("std");

pub const Codes = struct {
    pub const Markers = struct {
        pub const ESC = "\x1b[";
        pub const OSC = "\x1b]";
        pub const ST = "\x1b\\"; // String Terminator (used to end OSC commands)
        pub const SEP = ";";
        pub const BELL = "\x07";

        pub const Apply = struct {
            pub const STYLE = "m";
            pub const CURSOR = "H";
            pub const SCROLLING_MARGINS = "r";
        };
    };

    pub const Modes = struct {
        pub const AltBuffer = struct {
            pub const ENABLE = "?1049h";
            pub const DISABLE = "?1049l";
        };

        pub const BracketedPaste = struct {
            pub const ENABLE = "?2004h";
            pub const DISABLE = "?2004l";
        };
        pub const FocusTracking = struct {
            pub const ENABLE = "?1004h";
            pub const DISABLE = "?1004l";
        };
        pub const LineWrap = struct {
            pub const ENABLE = "?7h";
            pub const DISABLE = "?7l";
        };
    };

    pub const Cursor = struct {
        pub const HIDE = "?25l";
        pub const SHOW = "?25h";

        pub const SAVE = "s";
        pub const RESTORE = "u";

        pub const UP = "A";
        pub const DOWN = "B";
        pub const FORWARD = "C";
        pub const BACK = "D";
        pub const NEXT_LINE = "E";
        pub const PREV_LINE = "F";
        pub const COLUMN = "G";

        pub const SHAPE = " q";

        pub const Shape = enum(u3) {
            BLINKING_BLOCK = 1,
            STEADY_BLOCK = 2,
            BLINKING_UNDERLINE = 3,
            STEADY_UNDERLINE = 4,
            BLINKING_BAR = 5,
            STEADY_BAR = 6,
        };
    };

    pub const Tabs = struct {
        pub const SET = "\x1bH"; // Note: This is an ESC sequence, not CSI
        pub const CLEAR_CURRENT = "0g";
        pub const CLEAR_ALL = "3g";
    };

    pub const Viewport = struct {
        pub const SCROLL_UP = "S";
        pub const SCROLL_DOWN = "T";
    };

    pub const Edit = struct {
        pub const INSERT_LINE = "L";
        pub const DELETE_LINE = "M";
    };

    pub const Erase = struct {
        pub const DISPLAY = "J";
        pub const LINE = "K";

        pub const SCREEN = "2J";
        pub const SCREEN_AND_SCROLLBACK = "3J";
        pub const LINE_ALL = "2K";
        pub const LINE_TO_END = "0K";
    };

    pub const Query = struct {
        pub const DEVICE_ATTRIBUTES = "c"; // Asks for VT level
        pub const CURSOR_POSITION = "6n"; // Asks for X/Y position
        pub const THEME_BACKGROUND = "11;?"; // OSC query for background color
    };

    pub const OSC_Command = struct {
        pub const TITLE = "0";
        pub const HYPERLINK = "8";
        pub const CLIPBOARD = "52";
    };

    pub const Charset = struct {
        pub const ALT_ENABLE = "\x0E";
        pub const ALT_DISABLE = "\x0F";
    };

    pub const Mouse = struct {
        pub const ENABLE_TRACKING = "?1003h";
        pub const ENABLE_SGR = "?1006h";
        pub const DISABLE_TRACKING = "?1003l";
        pub const DISABLE_SGR = "?1006l";
    };

    pub const Style = struct {
        pub const RESET = "0";

        pub const Colors = struct {
            pub const Foreground = struct {
                pub const BLACK = "30";
                pub const RED = "31";
                pub const GREEN = "32";
                pub const YELLOW = "33";
                pub const BLUE = "34";
                pub const MAGENTA = "35";
                pub const CYAN = "36";
                pub const WHITE = "37";
            };

            pub const Background = struct {
                pub const BLACK = "40";
                pub const RED = "41";
                pub const GREEN = "42";
                pub const YELLOW = "43";
                pub const BLUE = "44";
                pub const MAGENTA = "45";
                pub const CYAN = "46";
                pub const WHITE = "47";
            };
        };

        pub const Enable = struct {
            pub const BOLD = "1";
            pub const DIM = "2";
            pub const ITALIC = "3";
            pub const UNDERLINE = "4";
            pub const REVERSE = "7";
            pub const STRIKETHROUGH = "9";
        };

        pub const Disable = struct {
            pub const BOLD = "22";
            pub const DIM = "22";
            pub const ITALIC = "23";
            pub const UNDERLINE = "24";
            pub const REVERSE = "27";
            pub const STRIKETHROUGH = "29";
        };
    };
};

// --- BUFFER & MODES ---

pub fn open_alternate_buffer(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Cursor.SAVE ++
        Codes.Markers.ESC ++ Codes.Modes.AltBuffer.ENABLE ++
        Codes.Markers.ESC ++ Codes.Erase.SCREEN);
}

pub fn restore_normal_buffer(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Modes.AltBuffer.DISABLE ++
        Codes.Markers.ESC ++ Codes.Cursor.RESTORE);
}

pub fn enable_mouse_tracking(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Mouse.ENABLE_TRACKING ++
        Codes.Markers.ESC ++ Codes.Mouse.ENABLE_SGR);
}

pub fn disable_mouse_tracking(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Mouse.DISABLE_SGR ++
        Codes.Markers.ESC ++ Codes.Mouse.DISABLE_TRACKING);
}

pub fn hide_cursor(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Cursor.HIDE);
}

pub fn show_cursor(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Cursor.SHOW);
}

pub fn set_cursor_shape(out: *std.Io.Writer, shape: Codes.Cursor.Shape) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        @intFromEnum(shape),
        Codes.Cursor.SHAPE,
    });
}

// --- TAB STOPS ---

pub fn set_tab_stop(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Tabs.SET);
}

pub fn clear_tab_stop(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Tabs.CLEAR_CURRENT);
}

pub fn clear_all_tab_stops(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Tabs.CLEAR_ALL);
}

pub const Position = struct { x: u16, y: u16 };
pub fn move_cursor(out: *std.Io.Writer, pos: Position) !void {
    try out.print("{s}{d};{d}{s}", .{
        Codes.Markers.ESC,
        pos.y + 1,
        pos.x + 1,
        Codes.Markers.Apply.CURSOR,
    });
}

pub fn set_scrolling_margins(out: *std.Io.Writer, top: u16, bottom: u16) !void {
    try out.print("{s}{d}{s}{d}{s}", .{
        Codes.Markers.ESC,
        top + 1,
        Codes.Markers.SEP,
        bottom + 1,
        Codes.Markers.Apply.SCROLLING_MARGINS,
    });
}

pub fn scroll_up(out: *std.Io.Writer, lines: u16) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        lines,
        Codes.Viewport.SCROLL_UP,
    });
}

pub fn scroll_down(out: *std.Io.Writer, lines: u16) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        lines,
        Codes.Viewport.SCROLL_DOWN,
    });
}

// --- EDITING & ERASING ---

pub fn insert_lines(out: *std.Io.Writer, lines: u16) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        lines,
        Codes.Edit.INSERT_LINE,
    });
}

pub fn delete_lines(out: *std.Io.Writer, lines: u16) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        lines,
        Codes.Edit.DELETE_LINE,
    });
}

pub const ClearMode = enum(u2) {
    FROM_CURSOR_TO_END = 0,
    FROM_START_TO_CURSOR = 1,
    ALL = 2,
};

pub fn clear_screen(out: *std.Io.Writer, mode: ClearMode) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        @intFromEnum(mode),
        Codes.Erase.DISPLAY,
    });
}

pub fn clear_line(out: *std.Io.Writer, mode: ClearMode) !void {
    try out.print("{s}{d}{s}", .{
        Codes.Markers.ESC,
        @intFromEnum(mode),
        Codes.Erase.LINE,
    });
}

// --- STYLING ---

pub const Style = struct {
    // Colors
    foreground: ?Color = null,
    background: ?Color = null,

    // Effects
    bold: ?bool = null,
    dim: ?bool = null,
    italic: ?bool = null,
    underline: ?bool = null,
    reverse: ?bool = null,
    strikethrough: ?bool = null,

    pub const Color = union(enum) {
        ansi: Ansi,
        palette: u8,
        truecolor: struct { r: u8, g: u8, b: u8 },

        pub const Ansi = enum(u3) {
            BLACK,
            RED,
            GREEN,
            YELLOW,
            BLUE,
            MAGENTA,
            CYAN,
            WHITE,
        };
    };
};

pub fn reset_style(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Style.RESET ++ Codes.Markers.Apply.STYLE);
}

pub fn set_style(out: *std.Io.Writer, opts: Style) !void {
    if (opts.foreground == null and opts.background == null and
        opts.bold == null and opts.dim == null and
        opts.italic == null and opts.underline == null and
        opts.reverse == null and opts.strikethrough == null) return;

    try out.writeAll(Codes.Markers.ESC);

    var is_first = true;

    const fg_ansi_map, const bg_ansi_map = comptime blk: {
        const fields = std.meta.fields(Style.Color.Ansi);
        var fg: [fields.len][]const u8 = undefined;
        var bg: [fields.len][]const u8 = undefined;

        for (fields) |f| {
            fg[f.value] = @field(Codes.Style.Colors.Foreground, f.name);
            bg[f.value] = @field(Codes.Style.Colors.Background, f.name);
        }
        break :blk .{ fg, bg };
    };

    if (opts.foreground) |color| {
        switch (color) {
            .ansi => |ansi| try out.writeAll(fg_ansi_map[@intFromEnum(ansi)]),
            .palette => |idx| try out.print("38;5;{d}", .{idx}),
            .truecolor => |c| try out.print("38;2;{d};{d};{d}", .{ c.r, c.g, c.b }),
        }
        is_first = false;
    }

    if (opts.background) |color| {
        if (!is_first) try out.writeAll(Codes.Markers.SEP);

        switch (color) {
            .ansi => |ansi| try out.writeAll(bg_ansi_map[@intFromEnum(ansi)]),
            .palette => |idx| try out.print("48;5;{d}", .{idx}),
            .truecolor => |c| try out.print("48;2;{d};{d};{d}", .{ c.r, c.g, c.b }),
        }
        is_first = false;
    }

    const fields = .{ "bold", "dim", "italic", "underline", "reverse", "strikethrough" };
    inline for (fields) |field_name| {
        if (@field(opts, field_name)) |value| {
            if (!is_first) try out.writeAll(Codes.Markers.SEP);

            const upper_name = comptime blk: {
                var buf: [field_name.len]u8 = undefined;
                for (field_name, 0..) |c, i| buf[i] = std.ascii.toUpper(c);
                break :blk buf[0..];
            };

            if (value)
                try out.writeAll(@field(Codes.Style.Enable, upper_name))
            else
                try out.writeAll(@field(Codes.Style.Disable, upper_name));

            is_first = false;
        }
    }

    try out.writeAll(Codes.Markers.Apply.STYLE);
}

// --- CHARSETS ---

pub fn enable_alt_charset(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Charset.ALT_ENABLE);
}

pub fn disable_alt_charset(out: *std.Io.Writer) !void {
    try out.writeAll(Codes.Charset.ALT_DISABLE);
}

// --- OPERATING SYSTEM COMMANDS (OSC) ---

pub fn set_window_title(out: *std.Io.Writer, title: []const u8) !void {
    try out.print("{s}{s};{s}{s}", .{ Codes.Markers.OSC, Codes.OSC_Command.TITLE, title, Codes.Markers.BELL });
}

pub fn create_hyperlink(out: *std.Io.Writer, text: []const u8, url: []const u8) !void {
    try out.print("{s}{s};;{s}{s}{s}{s}{s};;{s}", .{
        Codes.Markers.OSC,
        Codes.OSC_Command.HYPERLINK,
        url,
        Codes.Markers.ST,
        text,
        Codes.Markers.OSC,
        Codes.OSC_Command.HYPERLINK,
        Codes.Markers.ST,
    });
}

pub fn copy_to_clipboard(out: *std.Io.Writer, base64_text: []const u8) !void {
    try out.print("{s}{s};c;{s}{s}", .{ Codes.Markers.OSC, Codes.OSC_Command.CLIPBOARD, base64_text, Codes.Markers.ST });
}

// --- STATE QUERIES ---

pub fn query_cursor_position(out: *std.Io.Writer, in: *std.Io.Reader) !Position {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Query.CURSOR_POSITION);
    try out.flush();

    const resp = try in.takeDelimiterInclusive('R') catch return error.InvalidResponse;
    const start_idx = std.mem.lastIndexOf(u8, resp, "\x1b[") orelse return error.InvalidResponse;

    var it = std.mem.splitScalar(u8, resp[start_idx + 2 ..], ';');
    const r_str = it.next() orelse return error.InvalidResponse;
    const c_str = it.next() orelse return error.InvalidResponse;

    const r = try std.fmt.parseInt(u16, r_str, 10);
    const c = try std.fmt.parseInt(u16, c_str, 10);

    return Position{ .x = c - 1, .y = r - 1 };
}

pub const Capabilities = struct {
    // --- Base Terminal Capabilities ---

    /// Supports basic ANSI styling, colors, and cursor movements (VT100 baseline).
    /// If this is false, the terminal is highly restricted (dumb terminal).
    basic_ansi: bool = false,

    /// Supports 8-bit control characters (C1 controls) instead of just 7-bit ASCII.
    eight_bit_controls: bool = false,

    /// Supports rectangular area operations. Allows the terminal to copy, paste,
    /// fill, or erase specific rectangular blocks of text on the screen.
    rectangular_editing: bool = false,

    /// Supports setting left and right scrolling margins, allowing you to restrict
    /// scrolling to a specific vertical column on the screen.
    left_right_margins: bool = false,

    // --- Specific Hardware Extensions ---

    /// The terminal can dynamically resize to 132 columns wide
    /// (historically used for wide accounting spreadsheets).
    columns_132: bool = false,

    /// The terminal has a local printer attached (mostly a legacy hardware feature).
    printer_port: bool = false,

    /// Supports ReGIS (Remote Graphic Instruction Set), an older vector graphics format.
    regis_graphics: bool = false,

    /// Supports Sixel Graphics. Crucial modern capability for rendering bitmap images.
    sixel_graphics: bool = false,

    /// Supports DECSED. Allows marking specific characters on the screen as "erasable".
    selective_erase: bool = false,

    /// Supports DRCS (Dynamically Redefinable Character Set). Allows downloading custom fonts.
    soft_character_set: bool = false,

    /// Allows the application to reprogram the terminal's keyboard byte sequences.
    user_defined_keys: bool = false,

    /// Supports swapping out standard ASCII characters for localized language symbols.
    national_replacement_charsets: bool = false,

    /// The terminal has a built-in character set for rendering math and technical symbols.
    technical_characters: bool = false,

    /// Supports terminal-level windowing (splitting the viewport natively).
    user_windows: bool = false,

    /// The terminal buffer can be scrolled left and right, not just up and down.
    horizontal_scrolling: bool = false,

    /// The terminal explicitly reports support for standard ANSI colors.
    ansi_color: bool = false,

    /// Supports ANSI standard pointing devices (mice, tablets).
    ansi_text_locator: bool = false,
};

pub fn query_device_attributes(out: *std.Io.Writer, in: *std.Io.Reader) !Capabilities {
    try out.writeAll(Codes.Markers.ESC ++ Codes.Query.DEVICE_ATTRIBUTES);
    try out.flush();

    const resp = try in.takeDelimiterExclusive('c');
    var caps = Capabilities{};

    const start_idx = std.mem.lastIndexOf(u8, resp, "\x1b[?") orelse return caps;
    var it = std.mem.splitScalar(u8, resp[start_idx + 3 ..], ';');

    if (it.next()) |base_str| {
        const base = std.fmt.parseInt(u16, base_str, 10) catch 0;

        if (base == 1 or base >= 62) caps.basic_ansi = true;
        if (base >= 62) caps.eight_bit_controls = true;
        if (base >= 63) caps.rectangular_editing = true;
        if (base >= 64) caps.left_right_margins = true;
    }

    while (it.next()) |ext_str| {
        const ext = std.fmt.parseInt(u16, ext_str, 10) catch continue;
        switch (ext) {
            1 => caps.columns_132 = true,
            2 => caps.printer_port = true,
            3 => caps.regis_graphics = true,
            4 => caps.sixel_graphics = true,
            6 => caps.selective_erase = true,
            7 => caps.soft_character_set = true,
            8 => caps.user_defined_keys = true,
            9 => caps.national_replacement_charsets = true,
            15 => caps.technical_characters = true,
            18 => caps.user_windows = true,
            21 => caps.horizontal_scrolling = true,
            22 => caps.ansi_color = true,
            29 => caps.ansi_text_locator = true,
            else => {},
        }
    }

    return caps;
}

pub fn query_theme_background(out: *std.Io.Writer, in: *std.Io.Reader) !?Style.Color {
    try out.writeAll(Codes.Markers.OSC ++ Codes.Query.THEME_BACKGROUND ++ Codes.Markers.ST);
    try out.flush();

    var buf: [64]u8 = undefined;
    var i: usize = 0;

    const State = enum { normal, expect_backslash };
    var state = State.normal;

    while (i < buf.len) {
        const b = try in.readByte();
        buf[i] = b;
        i += 1;

        switch (state) {
            .normal => {
                if (b == '\x07') break;
                if (b == '\x1b') state = .expect_backslash;
                continue;
            },
            .expect_backslash => {
                if (b == '\\') break;
                state = .normal;
                if (b == '\x07') break;
                if (b == '\x1b') state = .expect_backslash;
            },
        }
    }

    const resp = buf[0..i];
    const rgb_idx = std.mem.indexOf(u8, resp, "rgb:");
    if (rgb_idx) |start| {
        const end_idx = std.mem.indexOfAny(u8, resp[start..], "\x1b\x07") orelse (resp.len - start);
        const rgb_str = resp[start + 4 .. start + end_idx];

        var it = std.mem.splitScalar(u8, rgb_str, '/');
        const r_str = it.next() orelse return null;
        const g_str = it.next() orelse return null;
        const b_str = it.next() orelse return null;

        const r = std.fmt.parseInt(u16, r_str, 16) catch return null;
        const g = std.fmt.parseInt(u16, g_str, 16) catch return null;
        const b = std.fmt.parseInt(u16, b_str, 16) catch return null;

        const r8: u8 = @intCast(if (r_str.len <= 2) r else r / 257);
        const g8: u8 = @intCast(if (g_str.len <= 2) g else g / 257);
        const b8: u8 = @intCast(if (b_str.len <= 2) b else b / 257);

        return Style.Color{ .truecolor = .{ .r = r8, .g = g8, .b = b8 } };
    }

    return null;
}
