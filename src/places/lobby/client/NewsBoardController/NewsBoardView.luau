--!strict
-- What is drawn on a news board (concept 7.1, ADR 0027): a red title band, the latest update and the
-- next one, each with its caption. Pixels of the SurfaceGui; the canvas is always CanvasHeight high,
-- so a bigger board shows bigger text and nothing is ever cut off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Style = require(UiFolder:WaitForChild("Components"):WaitForChild("Style"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local LobbyConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Lobby")) :: any
local NewsText = require(script.Parent:WaitForChild("NewsText"))

export type NewsBoardView = { root: Frame, set: (lines: NewsText.Lines) -> () }

local Display = LobbyConfig.Display
local config = Display.NewsBoard

local NewsBoardView = {}

function NewsBoardView.new(width: number): NewsBoardView
	local root = Style.frame("Board", Color3.fromRGB(config.FrameRGB[1], config.FrameRGB[2], config.FrameRGB[3]), 1)
	root.Size = UDim2.fromScale(1, 1)
	Style.corner(root, UDim.new(0, config.Corner))

	local function plate(name: string, colour: Color3, inset: number, zIndex: number): Frame
		local frame = Style.frame(name, colour, zIndex)
		Style.place(frame, {
			x = inset,
			y = inset,
			width = width - 2 * inset,
			height = config.CanvasHeight - 2 * inset,
		})
		Style.corner(frame, UDim.new(0, math.max(0, config.Corner - inset)))
		frame.Parent = root
		return frame
	end
	local edge = config.Frame + config.Border
	plate("Border", Theme.Colours.Snow, config.Frame, 2)
	plate("Face", Theme.Surface, edge, 3)

	local header = Style.frame("Header", Theme.Colours.Primary, 4)
	Style.place(header, { x = edge, y = edge, width = width - 2 * edge, height = config.Header })
	Style.gradient(header, Style.Sequence.Header)
	header.Parent = root

	local function text(name: string, size: number, y: number, height: number, options: Style.LabelOptions): TextLabel
		local label = Style.label(name, "", size, 5, options)
		local x = edge + config.PaddingX
		Style.place(label, { x = x, y = y, width = width - 2 * x, height = height })
		label.TextWrapped = false -- one line each; a long one gets smaller
		label.Parent = root
		return label
	end
	local title = text("Title", config.TitleSize, edge, config.Header, { display = true })
	title.Text = Theme.Config.Text.NewsTitle

	local captionHeight = math.ceil(config.CaptionSize * Display.TextLine)
	local valueHeight = math.ceil(config.ValueSize * Display.DisplayLine)
	local pair = captionHeight - config.LineOverlap + valueHeight
	local top = edge + config.Header
	local bottom = config.CanvasHeight - edge - config.PaddingY
	local gap = (bottom - top - 2 * pair) / 2 -- above each pair
	local function entry(name: string, caption: string, y: number): TextLabel
		text(`{name}Caption`, config.CaptionSize, y, captionHeight, { bold = true, muted = true }).Text = caption
		return text(name, config.ValueSize, y + captionHeight - config.LineOverlap, valueHeight, { display = true })
	end
	local last = entry("LatestUpdate", config.Text.LatestUpdate, top + gap)
	local nextUpdate = entry("NextUpdate", config.Text.NextUpdate, top + 2 * gap + pair)

	-- The digits differ in width, so a centred countdown would wobble every second. It starts at a
	-- fixed place instead, and is centred again only when it gets shorter.
	local inset = edge + config.PaddingX
	local length = 0 -- characters of the countdown that is centred; 0 for none
	local function centre()
		local bounds = nextUpdate.TextBounds.X
		if length == 0 and nextUpdate.TextXAlignment == Enum.TextXAlignment.Left and bounds > 0 then
			length = #nextUpdate.Text
			local x = math.max(inset, math.floor((width - bounds) / 2))
			nextUpdate.Position = UDim2.fromOffset(x, nextUpdate.Position.Y.Offset)
		end
	end
	nextUpdate:GetPropertyChangedSignal("TextBounds"):Connect(centre)

	return table.freeze({
		root = root,
		set = function(lines: NewsText.Lines)
			local counting = lines.state == "Countdown"
			last.Text = lines.last
			nextUpdate.AutoLocalize = lines.state == "Soon" -- the only one that is words
			nextUpdate.TextColor3 = if counting then Theme.Colours.Select else Theme.Text
			nextUpdate.Text = lines.next
			nextUpdate.TextXAlignment = if counting then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
			if not counting then
				length = 0
				nextUpdate.Position = UDim2.fromOffset(inset, nextUpdate.Position.Y.Offset)
			elseif #lines.next ~= length then
				length = 0
				centre()
			end
			root:SetAttribute("State", lines.state) -- for playtests
		end,
	})
end

return table.freeze(NewsBoardView)
