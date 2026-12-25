/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// `--snapshot FOLDER FILE.png`: loads one of the person's games exactly as playing it would (same address, same content
// rules, no network), saves a picture and prints what the game wrote to the console. For an agent making a game, which
// runs it on an off-screen display.
namespace Cabinet.Snapshot {
    // Long enough for a game to draw its first frames
    private const uint SETTLE_MS = 2000;
    private const uint GIVE_UP_MS = 30000;

    public int run (string folder_path, string file_path) {
        var library = new Library ();
        var folder = File.new_for_commandline_arg (folder_path);
        var id = folder.get_basename ();
        // Compared resolved: the home folder is reached through a link (/home is /var/home)
        var parent = folder.get_parent ();
        var real = parent != null ? Posix.realpath (parent.get_path ()) : null;
        if (real == null || real != Posix.realpath (library.own_dir.get_path ()) || !folder.get_child ("index.html").query_exists ()) {
            printerr ("%s is not a game: it needs to be a folder in %s with an index.html.\n", folder_path, library.own_dir.get_path ());
            return 2;
        }

        // Inside an application with Cabinet's id: WebKit names its page process after it, and the sandbox refuses any other
        var application = new Gtk.Application (Application.ID, ApplicationFlags.NON_UNIQUE);
        var status = 1;
        application.activate.connect (() => {
            application.hold ();
            take.begin (application, library, new Game (id, folder, false), file_path, (obj, res) => {
                status = take.end (res);
                application.release ();
            });
        });
        application.run (null);
        return status;
    }

    private async int take (Gtk.Application application, Library library, Game game, string file_path) {
        GameView.register (library);
        var view = new GameView ();
        // Script errors and refused requests arrive here
        view.get_settings ().enable_write_console_messages_to_stdout = true;
        var window = new Gtk.Window () { application = application, default_width = 960, default_height = 640, child = view };

        var status = 1;
        var done = false;
        SourceFunc finished = take.callback;
        SourceFunc finish = () => {
            if (!done) {
                done = true;
                Idle.add ((owned) finished);
            }
            return Source.REMOVE;
        };
        view.load_changed.connect ((event) => {
            if (event != WebKit.LoadEvent.FINISHED) {
                return;
            }

            Timeout.add (SETTLE_MS, () => {
                view.get_snapshot.begin (WebKit.SnapshotRegion.VISIBLE, WebKit.SnapshotOptions.NONE, null, (obj, res) => {
                    try {
                        var texture = view.get_snapshot.end (res);
                        if (texture.save_to_png (file_path)) {
                            status = 0;
                        } else {
                            printerr ("Could not write %s\n", file_path);
                        }
                    } catch (Error e) {
                        printerr ("No picture: %s\n", e.message);
                    }

                    finish ();
                });
                return Source.REMOVE;
            });
        });
        Timeout.add (GIVE_UP_MS, () => {
            if (!done) {
                printerr ("The game did not finish loading.\n");
            }
            finish ();
            return Source.REMOVE;
        });

        window.present ();
        view.run (game);
        yield;
        window.destroy ();
        return status;
    }
}
