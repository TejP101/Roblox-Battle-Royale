print("Hello world, from client!")

local MatchStatusUI = require(script.MatchStatusUI)
MatchStatusUI.start()
script.Destroying:Connect(MatchStatusUI.stop)
