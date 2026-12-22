/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

public class Cabinet.Application : Gtk.Application {
    public const string ID = "com.oculusdesktop.Cabinet";

    private Library library;
    private MainWindow? window = null;

    public Application () {
        Object (application_id: ID, flags: ApplicationFlags.DEFAULT_FLAGS);
    }

    protected override void startup () {
        base.startup ();
        Granite.init ();
        Gtk.Window.set_default_icon_name (ID);
        library = new Library ();

        var quit_action = new SimpleAction ("quit", null);
        quit_action.activate.connect (quit);
        add_action (quit_action);
        set_accels_for_action ("app.quit", { "<Control>q" });
        set_accels_for_action ("window.close", { "<Control>w" });
        set_accels_for_action ("win.new-game", { "<Control>n" });
        set_accels_for_action ("win.back", { "Escape", "<Alt>Left" });
    }

    protected override void activate () {
        if (window == null) window = new MainWindow (this, library);
        window.present ();
    }
}
