# Built only for `meson test`
src = meson.project_source_root() / 'src'

test_schemas = custom_target(
    'test-ai-schema',
    input: 'schemas' / 'com.oculusdesktop.ai.gschema.xml',
    output: 'gschemas.compiled',
    command: [find_program('glib-compile-schemas'), '--targetdir=@OUTDIR@', meson.current_source_dir() / 'schemas'],
    build_by_default: false,
)

test_env = [
    'CABINET_DATA_DIR=' + meson.project_source_root() / 'data',
    'GSETTINGS_BACKEND=memory',
    'GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
]

# Each test gets a session bus of its own: the program registers its application id there
dbus_run_session = find_program('dbus-run-session', required: false)

foreach name, source : {
    'library': 'LibraryTest.vala',
    'window': 'WindowTest.vala',
    'game-view': 'GameViewTest.vala',
}
    exe = executable(
        'test-' + name,
        source,
        'Common.vala',
        src / 'Application.vala',
        src / 'AiCheck.vala',
        src / 'AiOffDialog.vala',
        src / 'Game.vala',
        src / 'Library.vala',
        src / 'GameView.vala',
        src / 'Snapshot.vala',
        src / 'AgentRequest.vala',
        src / 'MainWindow.vala',
        dependencies: cabinet_deps,
        vala_args: ['--pkg', 'config', '--pkg', 'marble-core-1', '--vapidir', meson.project_source_root() / 'vapi'],
        c_args: ['-DPKGDATADIR="@0@"'.format(meson.project_source_root() / 'data'), '-DLOCALEDIR="/usr/share/locale"'],
        build_by_default: false,
    )
    if dbus_run_session.found()
        test(name, dbus_run_session, args: ['--', exe], env: test_env, depends: [exe, test_schemas], timeout: 90)
    endif
endforeach
