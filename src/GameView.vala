/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

// Runs one game. A game is a web page from its folder, served under game://<folder name>/ so it can read its own files
// and nothing else. The page may not load anything from outside, and leaving the game's address is refused.
public class Cabinet.GameView : WebKit.WebView {
    private static bool scheme_registered = false;
    private static Library? library = null;

    private const string CSP = "default-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob:; connect-src 'self'; "
                             + "frame-src 'none'; form-action 'none'";

    public static void register (Library lib) {
        library = lib;
        if (scheme_registered) return;
        scheme_registered = true;
        var context = WebKit.WebContext.get_default ();
        context.register_uri_scheme ("game", serve);
        context.get_security_manager ().register_uri_scheme_as_secure ("game");
    }

    public GameView () {
        Object ();
        var s = get_settings ();
        s.enable_developer_extras = false;
        s.javascript_can_open_windows_automatically = false;
        s.enable_write_console_messages_to_stdout = false;
        s.allow_file_access_from_file_urls = false;
        s.enable_media_stream = false;
        s.enable_webrtc = false;
        s.enable_site_specific_quirks = false;
        s.media_playback_requires_user_gesture = false;
        hexpand = vexpand = true;
        // Games are not web pages: no menu, no navigation
        context_menu.connect (() => true);
        decide_policy.connect (on_policy);
    }

    public void run (Game game) {
        load_uri ("game://%s/index.html".printf (game.id));
    }

    private bool on_policy (WebKit.PolicyDecision decision, WebKit.PolicyDecisionType type) {
        if (type == WebKit.PolicyDecisionType.NAVIGATION_ACTION || type == WebKit.PolicyDecisionType.NEW_WINDOW_ACTION) {
            var nav = ((WebKit.NavigationPolicyDecision) decision).navigation_action;
            var uri = nav.get_request ().uri;
            if (type == WebKit.PolicyDecisionType.NEW_WINDOW_ACTION || !uri.has_prefix ("game://")) {
                decision.ignore ();
                return true;
            }
        }
        return false;
    }

    private static void serve (WebKit.URISchemeRequest request) {
        try {
            var uri = Uri.parse (request.get_uri (), UriFlags.NONE);
            var game = library != null ? library.find (uri.get_host () ?? "") : null;
            if (game == null) throw new IOError.NOT_FOUND ("No such game");
            var rel = Uri.unescape_string (uri.get_path ()) ?? "/";
            if (rel == "/" || rel == "") rel = "/index.html";
            // A path may not climb out of the game's folder
            foreach (var part in rel.split ("/")) {
                if (part == "..") throw new IOError.PERMISSION_DENIED ("Outside the game");
            }
            var file = game.folder.resolve_relative_path (rel.substring (1));
            var real = Posix.realpath (file.get_path ());
            var root = Posix.realpath (game.folder.get_path ());
            if (real == null || root == null || !(real == root || real.has_prefix (root + "/"))) {
                throw new IOError.PERMISSION_DENIED ("Outside the game");
            }
            var info = file.query_info ("standard::content-type,standard::size", FileQueryInfoFlags.NONE);
            var stream = file.read ();
            var response = new WebKit.URISchemeResponse (stream, info.get_size ());
            response.set_content_type (ContentType.get_mime_type (info.get_content_type ()) ?? "application/octet-stream");
            var headers = new Soup.MessageHeaders (Soup.MessageHeadersType.RESPONSE);
            headers.append ("Content-Security-Policy", CSP);
            response.set_http_headers ((owned) headers);
            request.finish_with_response (response);
        } catch (Error e) {
            request.finish_error (e);
        }
    }
}
