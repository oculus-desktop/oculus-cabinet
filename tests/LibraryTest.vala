/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/* The shelf of games on disk: what is listed, how folders are named, and what the agent is told */

private Cabinet.Library library;

private void library_up () {
    sandbox_up ();
    library = new Cabinet.Library ();
    assert_cmpstr (library.own_dir.get_path (), CompareOperator.EQ, sandbox + "/Cabinet");
}

private void library_down () {
    library = null;
    remove_sandbox ();
}

private void test_games_and_metadata () {
    var own = library.own_dir.get_path ();
    put (own + "/maze/index.html", "<p>maze</p>");
    put (own + "/maze/meta.json", """{"title": "The Maze", "description": "Find the way out."}""");
    put (own + "/unfinished/meta.json", "{");
    put (own + "/.hidden/index.html", "x");
    put (own + "/stray.txt", "x");

    var maze = library.find ("maze");
    assert_cmpstr (maze.title, CompareOperator.EQ, "The Maze");
    assert_cmpstr (maze.description, CompareOperator.EQ, "Find the way out.");
    assert_true (maze.playable);
    assert_false (maze.bundled);

    var unfinished = library.find ("unfinished");
    assert_cmpstr (unfinished.title, CompareOperator.EQ, "unfinished");
    assert_false (unfinished.playable);
    assert_null (library.find (".hidden"));
    assert_null (library.find ("stray.txt"));

    var snake = library.find ("snake");
    assert_true (snake.bundled);
    assert_cmpstr (snake.title, CompareOperator.EQ, "Snake");
}

private void test_own_copy_wins () {
    put (library.own_dir.get_path () + "/snake/index.html", "mine");
    assert_false (library.find ("snake").bundled);
}

private void test_folder_names () {
    assert_cmpstr (library.free_slug ("  Space: The *Final* Game! "), CompareOperator.EQ, "space-the-final-game");
    assert_cmpstr (library.free_slug ("¿¡!?"), CompareOperator.EQ, "game");
    assert_cmpint (library.free_slug (string.nfill (60, 'a')).length, CompareOperator.EQ, 40);
    put (library.own_dir.get_path () + "/pong/index.html", "x");
    put (library.own_dir.get_path () + "/pong-2/index.html", "x");
    assert_cmpstr (library.free_slug ("Pong"), CompareOperator.EQ, "pong-3");
}

private void test_create_and_change () {
    try {
        var game = library.create ("Say \"Hi\"", "A game that greets you.");
        assert_cmpstr (game.id, CompareOperator.EQ, "say-hi");
        /* The quotes survive the trip through meta.json */
        assert_cmpstr (game.title, CompareOperator.EQ, "Say \"Hi\"");
        assert_false (game.playable);
        var brief = slurp (game.folder.get_path () + "/GAME.md");
        assert_true (brief.has_prefix ("# Say \"Hi\"\n\n## The game\n\nA game that greets you.\n"));
        assert_true (brief.has_suffix (slurp (library.rules_file.get_path ())));

        library.request_change (game, "Greet louder.");
        brief = slurp (game.folder.get_path () + "/GAME.md");
        assert_true ("## Change to make\n\nGreet louder." in brief);
        assert_false ("A game that greets you." in brief);
    } catch (Error e) {
        error (e.message);
    }
}

private void test_remix () {
    var source = library.own_dir.get_child ("source").get_path ();
    put (source + "/index.html", "<p>original</p>");
    put (source + "/meta.json", """{"title": "Original"}""");
    put (source + "/art/hero.svg", "<svg/>");
    FileUtils.symlink ("/etc/passwd", source + "/link");

    try {
        var copy = library.remix (new Cabinet.Game ("source", File.new_for_path (source), true));
        var path = copy.folder.get_path ();
        assert_cmpstr (copy.id, CompareOperator.EQ, "original");
        assert_false (copy.bundled);
        assert_cmpstr (slurp (path + "/art/hero.svg"), CompareOperator.EQ, "<svg/>");
        /* Links are not followed out of the game */
        assert_false (FileUtils.test (path + "/link", FileTest.EXISTS));
    } catch (Error e) {
        error (e.message);
    }
}

private void test_watching () {
    int changes = 0;
    library.changed.connect (() => changes++);
    put (library.own_dir.get_path () + "/new-one/index.html", "x");
    wait_for (() => changes > 0);
}

int main (string[] args) {
    test_setup (ref args);
    var suite = new TestSuite ("library");
    suite.add (new TestCase ("games", library_up, test_games_and_metadata, library_down));
    suite.add (new TestCase ("own-copy-wins", library_up, test_own_copy_wins, library_down));
    suite.add (new TestCase ("folder-names", library_up, test_folder_names, library_down));
    suite.add (new TestCase ("create-and-change", library_up, test_create_and_change, library_down));
    suite.add (new TestCase ("remix", library_up, test_remix, library_down));
    suite.add (new TestCase ("watching", library_up, test_watching, library_down));
    TestSuite.get_root ().add_suite ((owned) suite);
    var status = Test.run ();
    remove_sandbox ();
    return status;
}
