/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

public class Cabinet.MainWindow : Gtk.ApplicationWindow {
    private Library library;

    private Gtk.Stack stack;
    private Gtk.FlowBox grid;
    private Granite.Placeholder empty;
    private GameView view;
    private Granite.BackButton back_button;
    private Gtk.Button new_button;
    private Gtk.Label title_label;
    private Granite.Toast toast;

    public MainWindow (Gtk.Application application, Library library) {
        Object (application: application, title: _("Cabinet"), default_width: 900, default_height: 640);
        this.library = library;
        GameView.register (library);
        build ();
        library.changed.connect (fill);
        fill ();

        // For checking the window off-screen: CABINET_SCREENSHOT=<file>[,<seconds>[,<game>]] saves the window and quits
        var shot = Environment.get_variable ("CABINET_SCREENSHOT");
        if (shot != null) {
            var parts = shot.split (",");
            if (parts.length > 2) {
                var g = library.find (parts[2]);
                if (g != null) play (g);
            }
            Timeout.add_seconds (parts.length > 1 ? (uint) int.parse (parts[1]) : 4, () => {
                save_screenshot (parts[0]);
                return Source.REMOVE;
            });
        }
    }

    private void save_screenshot (string path) {
        var paintable = new Gtk.WidgetPaintable (this);
        var snapshot = new Gtk.Snapshot ();
        paintable.snapshot (snapshot, get_width (), get_height ());
        var node = snapshot.free_to_node ();
        var texture = get_native ().get_renderer ().render_texture (node, null);
        texture.save_to_png (path);
        print ("saved %s\n", path);
        application.quit ();
    }

    private void build () {
        var header = new Gtk.HeaderBar ();
        header.add_css_class (Granite.STYLE_CLASS_FLAT);
        back_button = new Granite.BackButton (_("Cabinet")) { visible = false };
        back_button.clicked.connect (show_shelf);
        header.pack_start (back_button);
        new_button = new Gtk.Button.with_label (_("New Game…")) { tooltip_text = _("Have your agent make a new game (Ctrl+N)") };
        new_button.clicked.connect (() => new_game ());
        header.pack_end (new_button);
        title_label = new Gtk.Label (_("Cabinet"));
        title_label.add_css_class ("title");
        header.title_widget = title_label;

        grid = new Gtk.FlowBox () {
            selection_mode = NONE,
            homogeneous = true,
            column_spacing = 12,
            row_spacing = 12,
            min_children_per_line = 1,
            max_children_per_line = 5,
            margin_start = 18,
            margin_end = 18,
            margin_top = 18,
            margin_bottom = 18,
            valign = START
        };

        empty = new Granite.Placeholder (_("No Games Yet")) {
            description = _("Describe a game and your agent will make it.")
        };

        view = new GameView ();
        stack = new Gtk.Stack ();
        stack.add_named (new Gtk.ScrolledWindow () { child = grid, hscrollbar_policy = NEVER }, "shelf");
        stack.add_named (empty, "empty");
        stack.add_named (view, "game");

        toast = new Granite.Toast ("");
        var overlay = new Gtk.Overlay () { child = stack };
        overlay.add_overlay (toast);
        // A flat window, which Stained Glass turns to glass: the header bar is part of the page
        titlebar = new Gtk.Grid () { visible = false };
        var page = new Marble.FlatPage ();
        page.append (header);
        overlay.vexpand = true;
        page.append (overlay);
        child = page;

        var new_action = new SimpleAction ("new-game", null);
        new_action.activate.connect (() => new_game ());
        add_action (new_action);
        var back_action = new SimpleAction ("back", null);
        back_action.activate.connect (() => {
            if (stack.visible_child_name == "game") show_shelf ();
        });
        add_action (back_action);
    }

    private void fill () {
        Gtk.Widget? c;
        while ((c = grid.get_first_child ()) != null) grid.remove (c);
        var games = library.games ();
        foreach (var g in games) {
            if (g.playable) grid.append (card (g));
        }
        if (stack.visible_child_name != "game") {
            stack.visible_child_name = grid.get_first_child () == null ? "empty" : "shelf";
        }
    }

    private Gtk.Widget card (Game game) {
        var title = new Gtk.Label (game.title) { xalign = 0, ellipsize = END };
        title.add_css_class ("heading");
        var sub = new Gtk.Label (game.bundled ? _("Comes with Cabinet") : game.description) {
            xalign = 0,
            wrap = true,
            lines = 2,
            ellipsize = END,
            max_width_chars = 24
        };
        sub.add_css_class (Granite.CssClass.DIM);
        sub.add_css_class (Granite.CssClass.SMALL);

        var play_button = new Gtk.Button.with_label (_("Play"));
        play_button.add_css_class (Granite.CssClass.SUGGESTED);
        play_button.clicked.connect (() => play (game));

        var change_button = new Gtk.Button.from_icon_name (game.bundled ? "edit-copy-symbolic" : "document-edit-symbolic") {
            tooltip_text = game.bundled ? _("Make a copy to change with your agent") : _("Change with your agent")
        };
        change_button.clicked.connect (() => change (game));

        var actions = new Gtk.Box (HORIZONTAL, 6) { margin_top = 6 };
        actions.append (play_button);
        actions.append (change_button);
        if (!game.bundled) {
            var folder_button = new Gtk.Button.from_icon_name ("folder-symbolic") { tooltip_text = _("Show the game's folder") };
            folder_button.clicked.connect (() => {
                new Gtk.FileLauncher (game.folder).open_containing_folder.begin (this, null);
            });
            actions.append (folder_button);
            var delete_button = new Gtk.Button.from_icon_name ("edit-delete-symbolic") { tooltip_text = _("Move to Trash") };
            delete_button.clicked.connect (() => trash (game));
            actions.append (delete_button);
        }

        var box = new Gtk.Box (VERTICAL, 2) { margin_start = 12, margin_end = 12, margin_top = 12, margin_bottom = 12 };
        box.append (new Gtk.Image.from_icon_name (Application.ID) { pixel_size = 48, halign = START, margin_bottom = 6 });
        box.append (title);
        box.append (sub);
        box.append (actions);
        var frame = new Gtk.Frame (null) { child = box };
        frame.add_css_class (Granite.CssClass.CARD);
        return frame;
    }

    private void play (Game game) {
        title_label.label = game.title;
        back_button.visible = true;
        new_button.visible = false;
        stack.visible_child_name = "game";
        view.run (game);
        view.grab_focus ();
    }

    private void show_shelf () {
        view.load_uri ("about:blank");
        title_label.label = _("Cabinet");
        back_button.visible = false;
        new_button.visible = true;
        // fill () leaves a running game on screen, so leave it here
        stack.visible_child_name = "shelf";
        fill ();
    }

    private void trash (Game game) {
        try {
            game.folder.trash ();
            toast.title = _("Moved “%s” to Trash").printf (game.title);
            toast.send_notification ();
        } catch (Error e) {
            toast.title = _("Could not move it to Trash");
            toast.send_notification ();
        }
        fill ();
    }

    // Asks for a description, then hands the folder to the agent
    private void new_game () {
        ask (_("New Game"), _("What should the game be?"), _("Create"), null, (text) => {
            try {
                var title = text.strip ().split ("\n")[0];
                if (title.length > 32) title = title.substring (0, 32).strip ();
                start_agent.begin (library.create (title, text.strip ()));
            } catch (Error e) {
                warning ("Could not create the game: %s", e.message);
                toast.title = _("Could not create the game");
                toast.send_notification ();
            }
        });
    }

    private void change (Game game) {
        ask (game.bundled ? _("Remix “%s”").printf (game.title) : _("Change “%s”").printf (game.title),
             _("What should be different?"), _("Start"), null, (text) => {
            try {
                var target = game.bundled ? library.remix (game) : game;
                library.request_change (target, text.strip ());
                start_agent.begin (target);
            } catch (Error e) {
                warning ("Could not start the change: %s", e.message);
                toast.title = _("Could not start the change");
                toast.send_notification ();
            }
        });
    }

    private async void start_agent (Game game) {
        try {
            yield AgentRequest.open (this, game.folder);
            toast.title = _("Your agent is opening in a terminal. Games appear here when they are ready.");
        } catch (Error e) {
            warning ("The agent could not be opened: %s", e.message);
            toast.title = _("Your agent could not be opened. In a terminal: oculus-agent, in %s").printf (game.folder.get_path ());
        }
        toast.send_notification ();
    }

    private delegate void TextHandler (string text);

    private void ask (string heading, string prompt, string action, string? initial, owned TextHandler handler) {
        var dialog = new Gtk.Window () {
            title = heading,
            modal = true,
            transient_for = this,
            default_width = 460,
            default_height = 260,
            destroy_with_parent = true
        };
        var text = new Gtk.TextView () { wrap_mode = WORD_CHAR, top_margin = 8, bottom_margin = 8, left_margin = 8, right_margin = 8 };
        if (initial != null) text.buffer.text = initial;
        var scroll = new Gtk.ScrolledWindow () { child = text, vexpand = true, has_frame = true };
        var cancel = new Gtk.Button.with_label (_("Cancel"));
        var ok = new Gtk.Button.with_label (action);
        ok.add_css_class (Granite.CssClass.SUGGESTED);
        ok.sensitive = false;
        text.buffer.changed.connect (() => ok.sensitive = text.buffer.text.strip () != "");
        cancel.clicked.connect (() => dialog.close ());
        ok.clicked.connect (() => {
            var t = text.buffer.text;
            dialog.close ();
            handler (t);
        });
        var buttons = new Gtk.Box (HORIZONTAL, 6) { halign = END };
        buttons.append (cancel);
        buttons.append (ok);
        var box = new Gtk.Box (VERTICAL, 12) { margin_start = 18, margin_end = 18, margin_top = 18, margin_bottom = 18 };
        box.append (new Gtk.Label (prompt) { xalign = 0 });
        box.append (scroll);
        box.append (new Gtk.Label (_("Your agent will make it in its own folder, after taking a snapshot.")) {
            xalign = 0, wrap = true, css_classes = { Granite.CssClass.DIM, Granite.CssClass.SMALL }
        });
        box.append (buttons);
        dialog.child = box;
        dialog.present ();
    }
}
