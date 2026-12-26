/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/* What a game can reach from inside the view, asked by the game itself and reported through its title */

private const string PROBE = """<!DOCTYPE html>
<title>loading</title>
<script>
async function probe (url) {
  try { const r = await fetch (url); return r.ok ? (await r.text ()).trim () : "refused"; }
  catch (e) { return "refused"; }
}
(async () => {
  const results = [];
  for (const url of ["data.txt", "..%2Fother%2Fsecret.txt", "game://other/secret.txt", "escape.txt",
                     "http://127.0.0.1:9/", "file:///etc/hostname"]) {
    results.push (await probe (url));
  }
  document.title = results.join ("|");
}) ();
</script>
""";

private void test_sandbox () {
    var library = new Cabinet.Library ();
    var own = library.own_dir.get_path ();
    put (own + "/probe/index.html", PROBE);
    put (own + "/probe/data.txt", "mine");
    put (own + "/other/secret.txt", "secret");
    put (sandbox + "/outside.txt", "outside");
    FileUtils.symlink (sandbox + "/outside.txt", own + "/probe/escape.txt");

    Cabinet.GameView.register (library);
    var view = new Cabinet.GameView ();
    var window = new Gtk.Window () { child = view };
    window.present ();
    view.run (library.find ("probe"));
    wait_for (() => view.title != null && "|" in view.title, 60);

    /* Its own files only: not a sibling's, not through "..", not through a link, not the network, not the disk */
    assert_cmpstr (view.title, CompareOperator.EQ, "mine|refused|refused|refused|refused|refused");

    /* The page cannot leave for the web either */
    view.load_uri ("https://example.invalid/");
    var until = get_monotonic_time () + 500 * TimeSpan.MILLISECOND;
    wait_for (() => get_monotonic_time () > until);
    assert_true (view.uri.has_prefix ("game://"));
    window.destroy ();
}

private void test_snapshot () {
    var own = sandbox + "/Cabinet";
    put (own + "/drawing/index.html", "<body style=\"background: red\">drawn</body>");
    var picture = sandbox + "/picture.png";

    /* Only games in the person's folder */
    assert_cmpint (Cabinet.Snapshot.run (sandbox, picture), CompareOperator.EQ, 2);
    assert_cmpint (Cabinet.Snapshot.run (own + "/missing", picture), CompareOperator.EQ, 2);
    assert_false (FileUtils.test (picture, FileTest.EXISTS));

    assert_cmpint (Cabinet.Snapshot.run (own + "/drawing", picture), CompareOperator.EQ, 0);
    try {
        var image = new Gdk.Pixbuf.from_file (picture);
        unowned uint8[] pixels = image.get_pixels_with_length ();
        var last = (image.height - 1) * image.rowstride + (image.width - 1) * image.n_channels;
        assert_cmpint (pixels[last], CompareOperator.EQ, 255);
        assert_cmpint (pixels[last + 1], CompareOperator.EQ, 0);
        assert_cmpint (pixels[last + 2], CompareOperator.EQ, 0);
    } catch (Error e) {
        error (e.message);
    }
}

int main (string[] args) {
    test_setup (ref args);
    var bus = bus_up ();
    if (!Gtk.init_check ()) {
        bus.stop ();
        remove_sandbox ();
        return 77;
    }

    var suite = new TestSuite ("game-view");
    suite.add (new TestCase ("sandbox", sandbox_up, test_sandbox, remove_sandbox));
    TestSuite.get_root ().add_suite ((owned) suite);
    TestSuite.get_root ().add (new TestCase ("snapshot", sandbox_up, test_snapshot, remove_sandbox));
    var status = Test.run ();
    bus_down (bus);
    remove_sandbox ();
    return status;
}
