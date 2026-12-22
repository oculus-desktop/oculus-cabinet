/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// The games that come with Cabinet and the ones the person's agent has made in ~/Cabinet.
public class Cabinet.Library : Object {
    public signal void changed ();

    public File own_dir { get; private set; }
    public File bundled_dir { get; private set; }
    public File rules_file { get; private set; }

    private FileMonitor? monitor = null;
    private uint refresh_source = 0;

    public Library () {
        var own = Environment.get_variable ("CABINET_DIR");
        own_dir = File.new_for_path (own != null && own != "" ? own : Path.build_filename (Environment.get_home_dir (), "Cabinet"));
        var data = Environment.get_variable ("CABINET_DATA_DIR") ?? Config.PKGDATADIR;
        bundled_dir = File.new_for_path (Path.build_filename (data, "games"));
        rules_file = File.new_for_path (Path.build_filename (data, "GAME-RULES.md"));
        try {
            DirUtils.create_with_parents (own_dir.get_path (), 0755);
            monitor = own_dir.monitor_directory (FileMonitorFlags.WATCH_MOVES, null);
            // An agent writes many files; wait for it to settle
            monitor.changed.connect (() => {
                if (refresh_source != 0) Source.remove (refresh_source);
                refresh_source = Timeout.add (400, () => {
                    refresh_source = 0;
                    changed ();
                    return Source.REMOVE;
                });
            });
        } catch (Error e) {
            warning ("Not watching %s: %s", own_dir.get_path (), e.message);
        }
    }

    public Game[] games () {
        var result = new GenericArray<Game> ();
        scan (bundled_dir, true, result);
        scan (own_dir, false, result);
        Game[] games = {};
        foreach (var g in result.data) games += g;
        return games;
    }

    public Game? find (string id) {
        foreach (var g in games ()) {
            // The person's own copy wins over a bundled game with the same name
            if (g.id == id && !g.bundled) return g;
        }
        foreach (var g in games ()) {
            if (g.id == id) return g;
        }
        return null;
    }

    private void scan (File dir, bool bundled, GenericArray<Game> result) {
        try {
            var e = dir.enumerate_children ("standard::name,standard::type", FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
            FileInfo info;
            while ((info = e.next_file ()) != null) {
                if (info.get_file_type () != FileType.DIRECTORY || info.get_name ().has_prefix (".")) continue;
                result.add (new Game (info.get_name (), dir.get_child (info.get_name ()), bundled));
            }
        } catch (Error err) {
            debug ("Nothing in %s: %s", dir.get_path (), err.message);
        }
    }

    // A folder name from a title: lower case letters, digits and dashes, not taken yet
    public string free_slug (string title) {
        var sb = new StringBuilder ();
        bool dash = false;
        foreach (var ch in title.down ().to_utf8 ()) {
            // to_utf8 keeps ASCII letters and digits only
            if ((ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')) {
                sb.append_c (ch);
                dash = false;
            } else if (!dash && sb.len > 0) {
                sb.append_c ('-');
                dash = true;
            }
        }
        var base_slug = sb.str.strip ();
        while (base_slug.has_suffix ("-")) base_slug = base_slug.substring (0, base_slug.length - 1);
        if (base_slug == "") base_slug = "game";
        if (base_slug.length > 40) base_slug = base_slug.substring (0, 40);
        var slug = base_slug;
        int n = 2;
        while (own_dir.get_child (slug).query_exists ()) slug = "%s-%d".printf (base_slug, n++);
        return slug;
    }

    // Copies a bundled game into the person's folder so it can be changed
    public Game remix (Game source) throws Error {
        var slug = free_slug (source.title);
        var dest = own_dir.get_child (slug);
        dest.make_directory_with_parents ();
        copy_tree (source.folder, dest);
        return new Game (slug, dest, false);
    }

    private void copy_tree (File from, File to) throws Error {
        var e = from.enumerate_children ("standard::name,standard::type", FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
        FileInfo info;
        while ((info = e.next_file ()) != null) {
            var src = from.get_child (info.get_name ());
            var dst = to.get_child (info.get_name ());
            if (info.get_file_type () == FileType.DIRECTORY) {
                dst.make_directory ();
                copy_tree (src, dst);
            } else if (info.get_file_type () == FileType.REGULAR) {
                src.copy (dst, FileCopyFlags.NONE);
            }
        }
    }

    // The brief the agent reads: the idea, then the rules every Cabinet game follows
    public Game create (string title, string idea) throws Error {
        var slug = free_slug (title);
        var dest = own_dir.get_child (slug);
        dest.make_directory_with_parents ();
        write_brief (dest, title, "## The game\n\n%s\n".printf (idea));
        var meta = "{\"title\": %s, \"description\": \"\"}\n".printf (Json.to_string (new Json.Node.alloc ().init_string (title), false));
        dest.get_child ("meta.json").replace_contents (meta.data, null, false, FileCreateFlags.NONE, null);
        return new Game (slug, dest, false);
    }

    // Starts a change to a game the person already has: the request goes in the brief
    public void request_change (Game game, string change) throws Error {
        write_brief (game.folder, game.title, "## Change to make\n\n%s\n\nThe game already exists in this folder; change it rather than starting over.\n".printf (change));
    }

    private void write_brief (File folder, string title, string body) throws Error {
        uint8[] rules;
        rules_file.load_contents (null, out rules, null);
        var text = "# %s\n\n%s\n%s".printf (title, body, (string) rules);
        folder.get_child ("GAME.md").replace_contents (text.data, null, false, FileCreateFlags.NONE, null);
    }
}
