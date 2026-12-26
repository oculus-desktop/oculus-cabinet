/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/* Every test works in a temporary home: the person's own games, trash and file associations are never touched */

[CCode (cname = "g_assert_cmpint", cheader_filename = "glib.h")]
extern void assert_cmpint64 (int64 n1, CompareOperator cmp, int64 n2);

public delegate bool Condition ();

public string sandbox;

public void test_setup (ref unowned string[] args) {
    try {
        sandbox = DirUtils.make_tmp ("cabinet-test-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }
    /* Before GLib first reads any of these */
    Environment.set_variable ("HOME", sandbox, true);
    Environment.set_variable ("XDG_DATA_HOME", sandbox + "/share", true);
    Environment.set_variable ("XDG_CONFIG_HOME", sandbox + "/config", true);
    Environment.set_variable ("XDG_CACHE_HOME", sandbox + "/cache", true);
    Environment.set_variable ("CABINET_DIR", sandbox + "/Cabinet", true);
    Environment.unset_variable ("OCULUS_MODELS_SOCKET");
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
}

/* The fixtures' halves: the temporary home is made afresh for every case. Its path stays the same, as GLib reads the
 * folders under it only once. */
public void sandbox_up () {
    assert_cmpint (DirUtils.create_with_parents (sandbox, 0700), CompareOperator.EQ, 0);
}

/* A session bus of our own, which the programs under test register on. up () takes the display and the runtime folder
 * away along with the session bus, so they are put back. */
public TestDBus bus_up () {
    string[] names = { "DISPLAY", "WAYLAND_DISPLAY", "XDG_RUNTIME_DIR" };
    string?[] before = {};
    foreach (unowned var name in names) {
        before += Environment.get_variable (name);
    }
    var bus = new TestDBus (TestDBusFlags.NONE);
    bus.up ();
    for (var i = 0; i < names.length; i++) {
        if (before[i] != null) {
            Environment.set_variable (names[i], before[i], true);
        }
    }
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", bus.get_bus_address (), true);
    return bus;
}

/* Stops the bus without ending this process over its connections to it */
public void bus_down (TestDBus bus) {
    try {
        Bus.get_sync (BusType.SESSION).exit_on_close = false;
        Bus.get_sync (BusType.SYSTEM).exit_on_close = false;
    } catch (IOError e) {
        error (e.message);
    }
    bus.stop ();
}

public void put (string path, string contents) {
    DirUtils.create_with_parents (Path.get_dirname (path), 0755);
    try {
        FileUtils.set_contents (path, contents);
    } catch (Error e) {
        error (e.message);
    }
}

public string slurp (string path) {
    string contents;
    try {
        FileUtils.get_contents (path, out contents);
    } catch (Error e) {
        error (e.message);
    }
    return contents;
}

public void wait_for (Condition condition, uint seconds = 10) {
    var deadline = get_monotonic_time () + seconds * TimeSpan.SECOND;
    while (!condition ()) {
        assert_cmpint64 (get_monotonic_time (), CompareOperator.LT, deadline);
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (1000);
        }
    }
}

public void remove_sandbox () {
    remove_tree (File.new_for_path (sandbox));
}

private void remove_tree (File file) {
    try {
        if (file.query_file_type (FileQueryInfoFlags.NOFOLLOW_SYMLINKS) == FileType.DIRECTORY) {
            var children = file.enumerate_children ("standard::name", FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
            FileInfo info;
            while ((info = children.next_file ()) != null) {
                remove_tree (file.get_child (info.get_name ()));
            }
        }
        file.delete ();
    } catch (Error e) {
        debug ("Left behind: %s", e.message);
    }
}
