/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

public class Cabinet.Game : Object {
    public string id { get; construct; }
    public File folder { get; construct; }
    // Games that come with Cabinet are read-only: remixing copies one first
    public bool bundled;
    public string title { get; set; }
    public string description { get; set; default = ""; }

    public Game (string id, File folder, bool bundled) {
        Object (id: id, folder: folder);
        this.bundled = bundled;
        title = id;
        read_meta ();
    }

    public bool playable {
        get { return folder.get_child ("index.html").query_exists (); }
    }

    private void read_meta () {
        try {
            uint8[] data;
            folder.get_child ("meta.json").load_contents (null, out data, null);
            var parser = new Json.Parser ();
            parser.load_from_data ((string) data);
            var o = parser.get_root ().get_object ();
            if (o.has_member ("title")) title = o.get_string_member ("title");
            if (o.has_member ("description")) description = o.get_string_member ("description");
        } catch (Error e) {
            // A game still being written has no meta.json yet; its folder name stands in for the title
            debug ("No meta for %s: %s", id, e.message);
        }
    }
}
