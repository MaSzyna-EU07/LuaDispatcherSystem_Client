# Was ist das

This is a client application for the Lua Dispatcher System for MaSzyna.

This is an application which serves as an editor and previewer of the current simualation state.
It is not necessary for playing the scenarios which use the Lua Dispatcher System.

# How to run

The code shared with the server is in the `lua/core` directory, which is a git submodule
([LuaDispatcherSystem_CORE](https://github.com/MaSzyna-EU07/LuaDispatcherSystem_CORE)).
Clone this repository with `git clone --recurse-submodules`, or run `git submodule update --init` in an existing clone.
Without it the `lua/core` directory is empty and the application does not start.

You must install LOVE2D (tested against 11.5): https://love2d.org/

Next, run this application like any other LOVE2D application from its main directory from the command line.
It is wise to make a `.bat` or `.sh` script to launch it. I am not providing it because the LOVE2D installation path can change.

Find more information here: https://love2d.org/wiki/Getting_Started#Running_Games

# Tests

The tests run in plain LuaJIT, without LOVE2D: the parts of LOVE2D they need are replaced with stand-ins. Run them from the repository root:

```
luajit tests/run.lua
```

Each `tests/test_*.lua` file runs in its own process, and then the tests of CORE (`lua/core/tests`), which the server runs too. The end-to-end test of the server and the client lives in the server repository (`tests/test_e2e.lua`).

# Tools

The `tools` folder holds snapshots, which print what the client has computed always in the same order, to compare the behavior before and after a change which the tests do not cover. Run them from the repository root:

- `luajit tools/snapshot_log.lua <file.dsl>` reads a log file of the server with the parser of the client and prints the objects, the IDs, the notifications and the log it has produced.
- `luajit tools/snapshot_rightpane.lua` records what the right pane builds, shows and writes to the tiles for one tile, two same tiles and two different ones. Its stand-in for the UI only records the widgets, so it has to follow the calls the right pane makes to the UI.

Take a snapshot before the change, make the change, take it again and compare:

```
luajit tools/snapshot_log.lua logs/lk2dev.dsl > before.txt
# ...the change...
luajit tools/snapshot_log.lua logs/lk2dev.dsl > after.txt
diff before.txt after.txt
```

A refactor should give no difference at all. It is worth making sure that a snapshot sees the change at all: break the changed code on purpose once and check that the snapshot differs.

The server has snapshots of the indexes and of the run-arounds of a project, a way to replay a moment of a session, and a check of the types with the Lua language server, which can check this repository too (see "Tools" in its README).

# Quick primer

The interface is something I will not really describe. It's really complicated, barebones and buggy.

Before launching, you must create a `settings.json` file with the following contents:

```json
{
	"scale": 1.5,
	"simPath": "C:/PATH/TO/MASZYNA/MAIN/DIRECTORY"
}
```

Otherwise the program will crash. There is no dialog for selecting the simulator's root directory.

Then click the Load button and select the project you wish to open. There is no "New Project" button yet.

At the bottom pane you have an option to refresh the debugging state.
When you launch the simulator, you can refresh the state and see changes in the simulation happen in real time in the schematic window.

This is not a well detailed description! Good luck figuring the rest out for yourself! Everything will change anyway.

## Credits
This repository contains code from external sources:
- Class implementation from https://github.com/bncastle/love2d-tutorial/blob/Episode4/class.lua (MIT license)
- JSON decoder/encoder implementation from https://github.com/rxi/json.lua (MIT license)
- Modified GSpot library (added luadoc) from... I actually don't know! Has the repo it was on been deleted? (custom license?)

The schematic graphics are modified graphics from Kolejarz and are free to use everywhere! They're basic 14x14 sprites, so why would I care about going after you for that lol