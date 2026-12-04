-- Park music player: switch between songs, mute, and change the volume.
-- Each player controls their own music.
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

-- Free, licensed tracks from the Roblox Creator Store (APM Music).
local SONGS = {
	{ name = "Carnival", id = "rbxassetid://1838796580" },
	{ name = "Fun Times", id = "rbxassetid://1841083941" },
	{ name = "Happy Island", id = "rbxassetid://9043824232" },
	{ name = "Sunny Groove", id = "rbxassetid://1841004684" },
	{ name = "Summertime", id = "rbxassetid://1842688949" },
}
local MAX_VOLUME = 1
local STEP = 0.1

local panel = script.Parent:WaitForChild("SettingsButton"):WaitForChild("Menu"):WaitForChild("Panel")
local trackBtn = panel.Track
local muteBtn = panel.Mute
local bar = panel.VolBar
local fill = bar.Fill
local volText = bar.VolText

local sounds = {}
for i, song in SONGS do
	local s = Instance.new("Sound")
	s.Name = "ParkMusic" .. i
	s.SoundId = song.id
	s.Looped = true
	s.Volume = 0
	s.Parent = SoundService
	sounds[i] = s
end

local current = 1
local volume = 0.5
local muted = false

local function targetVolume()
	return muted and 0 or volume * MAX_VOLUME
end

local function refresh()
	trackBtn.Text = "🎵 " .. SONGS[current].name
	muteBtn.Text = muted and "🔇" or "🔊"
	fill.Size = UDim2.fromScale(math.max(volume, 0.001), 1)
	volText.Text = muted and "Muted" or ("%d%%"):format(math.floor(volume * 100 + 0.5))
	for i, s in sounds do
		if i == current then
			if not s.IsPlaying then
				s:Play()
			end
			TweenService:Create(s, TweenInfo.new(0.6), { Volume = targetVolume() }):Play()
		else
			local tw = TweenService:Create(s, TweenInfo.new(0.6), { Volume = 0 })
			tw.Completed:Connect(function()
				if i ~= current then
					s:Stop()
				end
			end)
			tw:Play()
		end
	end
end

local function setVolume(v)
	volume = math.clamp(math.floor(v * 100 + 0.5) / 100, 0, 1)
	muted = false
	refresh()
end

trackBtn.Activated:Connect(function()
	current = current % #SONGS + 1
	sounds[current].TimePosition = 0
	refresh()
end)

muteBtn.Activated:Connect(function()
	muted = not muted
	refresh()
end)

panel.VolDown.Activated:Connect(function()
	setVolume(volume - STEP)
end)
panel.VolUp.Activated:Connect(function()
	setVolume(volume + STEP)
end)

-- Click or drag on the bar to set the volume directly.
local dragging = false
local function fromInput(input)
	local x = (input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X
	setVolume(x)
end
bar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		fromInput(input)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		fromInput(input)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

refresh()
