/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// Cabinet cannot start programs outside its sandbox. It asks the desktop to open a link instead:
// oculus-agent://cabinet?dir=<folder>. The desktop's agent launcher takes only folders inside ~/Cabinet, takes a
// snapshot, and runs the person's agent in a terminal there.
namespace Cabinet.AgentRequest {
    public async void open (Gtk.Window parent, File folder) throws Error {
        var url = "oculus-agent://cabinet?dir=%s".printf (Uri.escape_string (folder.get_path (), null, false));
        var launcher = new Gtk.UriLauncher (url);
        yield launcher.launch (parent, null);
    }
}
