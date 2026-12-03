--!nonstrict
--[[
	클라이언트 UI 도우미 (Instance 생성 단축)
]]

local Ui = {}

function Ui.new(className: string, props: { [string]: any }?, children: { Instance }?)
	local instance = Instance.new(className)
	for key, value in props or {} do
		(instance :: any)[key] = value
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	return instance
end

function Ui.corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 8)
	corner.Parent = parent
	return corner
end

function Ui.stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(90, 96, 112)
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

function Ui.padding(parent: Instance, all: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, all)
	padding.PaddingBottom = UDim.new(0, all)
	padding.PaddingLeft = UDim.new(0, all)
	padding.PaddingRight = UDim.new(0, all)
	padding.Parent = parent
	return padding
end

function Ui.list(parent: Instance, direction: Enum.FillDirection?, gap: number?, padding: number?)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction or Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, gap or 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	if padding then
		Ui.padding(parent, padding)
	end
	return layout
end

function Ui.text(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or Enum.Font.GothamMedium
	props.TextSize = props.TextSize or 14
	props.TextColor3 = props.TextColor3 or Color3.fromRGB(235, 238, 246)
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return Ui.new("TextLabel", props)
end

function Ui.button(text: string, props: { [string]: any }?): TextButton
	local button = Ui.new("TextButton", {
		Text = text,
		AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(58, 64, 84),
		TextColor3 = Color3.fromRGB(240, 243, 250),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 80, 0, 32),
	})
	for key, value in props or {} do
		(button :: any)[key] = value
	end
	Ui.corner(button, 8)
	return button
end

function Ui.roundFrame(props: { [string]: any }?): Frame
	local frame = Ui.new("Frame", props)
	frame.BorderSizePixel = 0
	return frame
end

-- 0~1 사이 값 → 색 (빨강 → 초록)
function Ui.ratioColor(ratio: number): Color3
	ratio = math.clamp(ratio, 0, 1)
	return Color3.fromRGB(235, 80, 80):Lerp(Color3.fromRGB(120, 220, 130), ratio)
end

return Ui
