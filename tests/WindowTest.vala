/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/* The application and its window driven as a person would, with a script in the agent launcher's place */

private Cabinet.Application app;

private T[] find_all<T> (Gtk.Widget widget) {
    T[] found = {};
    if (widget.get_type ().is_a (typeof (T))) {
        found += (T) widget;
    }

    for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
        foreach (var match in find_all<T> (child)) {
            found += match;
        }
    }

    return found;
}

private Gtk.Button? button (Gtk.Widget widget, string label_or_tooltip) {
    foreach (unowned var b in find_all<Gtk.Button> (widget)) {
        if (b.label == label_or_tooltip || b.tooltip_text == label_or_tooltip) {
            return b;
        }
    }

    return null;
}

private bool has_label (Gtk.Widget widget, string text) {
    foreach (unowned var label in find_all<Gtk.Label> (widget)) {
        if (label.label == text) {
            return true;
        }
    }

    return false;
}

private Gtk.Window? window_titled (string title) {
    foreach (unowned var window in Gtk.Window.list_toplevels ()) {
        if (window.visible && ((Gtk.Window) window).title == title) {
            return (Gtk.Window) window;
        }
    }

    return null;
}

private Gtk.Widget main_window () {
    return window_titled ("Cabinet");
}

private void test_ai_off () {
    var settings = new Settings ("com.oculusdesktop.ai");
    settings.set_boolean ("enabled", false);
    var quiet = new Cabinet.Application ();
    quiet.application_id = "com.oculusdesktop.Cabinet.Off";
    try {
        quiet.register ();
    } catch (Error e) {
        error (e.message);
    }
    quiet.activate ();
    wait_for (() => quiet.get_windows ().length () > 0);
    var dialog = quiet.get_windows ().data;
    assert_true (dialog is Cabinet.AiOffDialog);
    assert_cmpstr (((Cabinet.AiOffDialog) dialog).primary_text, CompareOperator.EQ, "AI is turned off");
    assert_null (window_titled ("Cabinet"));

    /* Starting it again shows the same dialog, not a second one */
    quiet.activate ();
    assert_cmpuint (quiet.get_windows ().length (), CompareOperator.EQ, 1);
    button (dialog, "Close").clicked ();
    assert_cmpuint (quiet.get_windows ().length (), CompareOperator.EQ, 0);
    settings.set_boolean ("enabled", true);
}

private void test_shelf () {
    app.activate ();
    wait_for (() => window_titled ("Cabinet") != null);
    var window = main_window ();
    assert_true (has_label (window, "Snake"));
    assert_true (has_label (window, "Comes with Cabinet"));
    assert_null (button (window, "Move to Trash"));

    /* A game the agent finishes appears by itself */
    put (sandbox + "/Cabinet/mine/index.html", "<title>Mine</title>");
    put (sandbox + "/Cabinet/mine/meta.json", """{"title": "Mine", "description": "All mine."}""");
    wait_for (() => has_label (window, "All mine."));
    assert_nonnull (button (window, "Move to Trash"));
}

private void test_play_and_back () {
    var window = main_window ();
    var stack = find_all<Gtk.Stack> (window)[0];
    button (window, "Play").clicked ();
    assert_cmpstr (stack.visible_child_name, CompareOperator.EQ, "game");
    assert_false (button (window, "New Game…").visible);

    var view = find_all<Cabinet.GameView> (window)[0];
    wait_for (() => view.uri != null && view.uri.has_prefix ("game://") && !view.is_loading, 60);
    window.activate_action ("win.back", null);
    /* The game is unloaded and the shelf is shown again */
    wait_for (() => view.uri == "about:blank", 60);
    assert_cmpstr (stack.visible_child_name, CompareOperator.EQ, "shelf");
    assert_true (button (window, "New Game…").visible);
}

private void test_new_game () {
    var window = main_window ();
    window.activate_action ("win.new-game", null);
    var dialog = window_titled ("New Game");
    var create = button (dialog, "Create");
    assert_false (create.sensitive);
    find_all<Gtk.TextView> (dialog)[0].buffer.text = "Breakout\nwith a very bouncy ball";
    assert_true (create.sensitive);
    create.clicked ();

    assert_null (window_titled ("New Game"));
    assert_true ("with a very bouncy ball" in slurp (sandbox + "/Cabinet/breakout/GAME.md"));
    wait_for (() => FileUtils.test (sandbox + "/opened", FileTest.EXISTS));
    wait_for (() => slurp (sandbox + "/opened").has_suffix ("\n"));
    assert_cmpstr (slurp (sandbox + "/opened"), CompareOperator.EQ, "oculus-agent://cabinet?dir=%s\n".printf (
        Uri.escape_string (sandbox + "/Cabinet/breakout", null, false)));
}

private void test_remix_bundled_game () {
    var window = main_window ();
    FileUtils.remove (sandbox + "/opened");
    button (window, "Make a copy to change with your agent").clicked ();
    var dialog = window_titled ("Remix “Snake”");
    find_all<Gtk.TextView> (dialog)[0].buffer.text = "Make the snake blue";
    button (dialog, "Start").clicked ();

    assert_true ("Make the snake blue" in slurp (sandbox + "/Cabinet/snake/GAME.md"));
    assert_true (FileUtils.test (sandbox + "/Cabinet/snake/index.html", FileTest.EXISTS));
    wait_for (() => FileUtils.test (sandbox + "/opened", FileTest.EXISTS));
}

int main (string[] args) {
    test_setup (ref args);
    /* The desktop's handler for oculus-agent: links, standing in: it notes what it was asked to open */
    put (sandbox + "/share/applications/fake-agent.desktop",
        "[Desktop Entry]\nType=Application\nName=Fake Agent\nExec=sh -c 'echo \"$1\" > %s/opened' sh %%u\n".printf (sandbox)
        + "MimeType=x-scheme-handler/oculus-agent;\n");
    put (sandbox + "/config/mimeapps.list", "[Default Applications]\nx-scheme-handler/oculus-agent=fake-agent.desktop\n");
    Environment.set_variable ("GDK_DEBUG", "no-portals", true);
    if (!Gtk.init_check ()) {
        remove_sandbox ();
        return 77;
    }

    app = new Cabinet.Application ();
    try {
        app.register ();
    } catch (Error e) {
        error (e.message);
    }

    Test.add_func ("/application/ai-off", test_ai_off);
    Test.add_func ("/window/shelf", test_shelf);
    Test.add_func ("/window/play-and-back", test_play_and_back);
    Test.add_func ("/window/new-game", test_new_game);
    Test.add_func ("/window/remix", test_remix_bundled_game);
    var status = Test.run ();
    remove_sandbox ();
    return status;
}
