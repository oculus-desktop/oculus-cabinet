/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/* The shelf of games on disk: what is listed, how folders are named, and what the agent is told */

private Cabinet.Library library;

private void test_games_and_metadata () {
    var own = library.own_dir.get_path ();
    put (own + "/maze/index.html", "<p>maze</p>");
    put (own + "/maze/meta.json", """{"title": "The Maze", "description": "Find the way out."}""");
    put (own + "/unfinished/meta.json", "{");
    put (own + "/.hidden/index.html", "x");
    put (own + "/stray.txt", "x");

    var maze = library.find ("maze");
    assert (maze.title == "The Maze" && maze.description == "Find the way out.");
    assert (maze.playable && !maze.bundled);

    var unfinished = library.find ("unfinished");
    assert (unfinished.title == "unfinished" && !unfinished.playable);
    assert (library.find (".hidden") == null);
    assert (library.find ("stray.txt") == null);

    var snake = library.find ("snake");
    assert (snake.bundled && snake.title == "Snake");
}

private void test_own_copy_wins () {
    put (library.own_dir.get_path () + "/snake/index.html", "mine");
    assert (!library.find ("snake").bundled);
}

private void test_folder_names () {
    assert (library.free_slug ("  Space: The *Final* Game! ") == "space-the-final-game");
    assert (library.free_slug ("¿¡!?") == "game");
    assert (library.free_slug (string.nfill (60, 'a')).length == 40);
    put (library.own_dir.get_path () + "/pong/index.html", "x");
    put (library.own_dir.get_path () + "/pong-2/index.html", "x");
    assert (library.free_slug ("Pong") == "pong-3");
}

private void test_create_and_change () {
    try {
        var game = library.create ("Say \"Hi\"", "A game that greets you.");
        assert (game.id == "say-hi");
        /* The quotes survive the trip through meta.json */
        assert (game.title == "Say \"Hi\"");
        assert (!game.playable);
        var brief = slurp (game.folder.get_path () + "/GAME.md");
        assert (brief.has_prefix ("# Say \"Hi\"\n\n## The game\n\nA game that greets you.\n"));
        assert (brief.has_suffix (slurp (library.rules_file.get_path ())));

        library.request_change (game, "Greet louder.");
        brief = slurp (game.folder.get_path () + "/GAME.md");
        assert ("## Change to make\n\nGreet louder." in brief);
        assert (!("A game that greets you." in brief));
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
        assert (copy.id == "original" && !copy.bundled);
        assert (slurp (path + "/art/hero.svg") == "<svg/>");
        /* Links are not followed out of the game */
        assert (!FileUtils.test (path + "/link", FileTest.EXISTS));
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
    library = new Cabinet.Library ();
    assert (library.own_dir.get_path () == sandbox + "/Cabinet");

    Test.add_func ("/library/games", test_games_and_metadata);
    Test.add_func ("/library/own-copy-wins", test_own_copy_wins);
    Test.add_func ("/library/folder-names", test_folder_names);
    Test.add_func ("/library/create-and-change", test_create_and_change);
    Test.add_func ("/library/remix", test_remix);
    Test.add_func ("/library/watching", test_watching);
    var status = Test.run ();
    remove_sandbox ();
    return status;
}
