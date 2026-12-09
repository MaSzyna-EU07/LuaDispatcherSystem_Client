-- Runs all `tests/test_*.lua` files and the ones of CORE (`lua/core/tests`), each in its own LuaJIT process, see `lua/core/Testing/Runner.lua`.
-- Usage, from the repository root: luajit tests/run.lua
-- The end-to-end test of the server and the client lives in the server repository (tests/test_e2e.lua).
local file = io.open("Communication/Communication.lua", "r")
if not file then
	print("Run the tests from the repository root: luajit tests/run.lua")
	os.exit(1)
end
file:close()

package.path = "./?.lua;" .. package.path
require("lua.core.Testing.Runner").run()
