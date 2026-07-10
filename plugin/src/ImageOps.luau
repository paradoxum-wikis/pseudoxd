local AssetService = game:GetService("AssetService")

local Config = require(assert(script.Parent):WaitForChild("Config") :: ModuleScript)

local ImageOps = {}

local ALPHA_OPAQUE = 8
local GRID_COLS, GRID_ROWS, GRID_FRAMES = 5, 5, 24
ImageOps.CELL_SIZE = 409

local function log(...)
	Config.log("image", ...)
end

function ImageOps.opaqueBounds(img)
	local size = img.Size
	local w, h = size.X, size.Y
	local buf = img:ReadPixelsBuffer(Vector2.zero, size)
	local minX, minY, maxX, maxY = w, h, -1, -1
	for y = 0, h - 1 do
		local row = y * w
		for x = 0, w - 1 do
			if buffer.readu8(buf, (row + x) * 4 + 3) >= ALPHA_OPAQUE then
				if x < minX then
					minX = x
				end
				if y < minY then
					minY = y
				end
				if x > maxX then
					maxX = x
				end
				if y > maxY then
					maxY = y
				end
			end
		end
	end
	if maxX < 0 then
		return nil
	end
	return Vector2.new(minX, minY), Vector2.new(maxX + 1, maxY + 1)
end

function ImageOps.crop(img, minV, maxV)
	local size = maxV - minV
	if size.X < 1 or size.Y < 1 then
		error("empty crop")
	end
	local buf = img:ReadPixelsBuffer(minV, size)
	local out = AssetService:CreateEditableImage({ Size = size })
	out:WritePixelsBuffer(Vector2.zero, size, buf)
	return out
end

function ImageOps.unionBounds(frames)
	local minX, minY = math.huge, math.huge
	local maxX, maxY = -math.huge, -math.huge
	local any = false
	for _, img in frames do
		local minV, maxV = ImageOps.opaqueBounds(img)
		if minV then
			any = true
			minX = math.min(minX, minV.X)
			minY = math.min(minY, minV.Y)
			maxX = math.max(maxX, maxV.X)
			maxY = math.max(maxY, maxV.Y)
		end
	end
	if not any then
		return nil
	end
	return Vector2.new(minX, minY), Vector2.new(maxX, maxY)
end

function ImageOps.fitCell(img, cellSize)
	local src = img.Size
	local scale = math.min(cellSize / src.X, cellSize / src.Y)
	local dw = math.min(cellSize, math.max(1, math.floor(src.X * scale + 0.5)))
	local dh = math.min(cellSize, math.max(1, math.floor(src.Y * scale + 0.5)))
	local ox = (cellSize - dw) // 2
	local oy = (cellSize - dh) // 2
	local cell = AssetService:CreateEditableImage({ Size = Vector2.new(cellSize, cellSize) })
	cell:DrawImageTransformed(
		Vector2.new(ox + dw * 0.5, oy + dh * 0.5),
		Vector2.new(scale, scale),
		0,
		img,
		{
			PivotPoint = Vector2.new(src.X * 0.5, src.Y * 0.5),
			SamplingMode = Enum.ResamplerMode.Default,
		}
	)
	return cell
end

function ImageOps.packGrid(frames, cropPad)
	local n = #frames
	if n == 0 then
		error("no frames")
	end
	local cs = ImageOps.CELL_SIZE
	local pad = cropPad or 0
	local captureSize = frames[1].Size

	local function padBounds(minV, maxV)
		if pad <= 0 then
			return minV, maxV
		end
		return Vector2.new(math.max(0, minV.X - pad), math.max(0, minV.Y - pad)),
			Vector2.new(math.min(captureSize.X, maxV.X + pad), math.min(captureSize.Y, maxV.Y + pad))
	end

	if n == 1 then
		local minV, maxV = ImageOps.opaqueBounds(frames[1])
		if not minV then
			error("oneshot: no opaque pixels after matte")
		end
		minV, maxV = padBounds(minV, maxV)
		local w, h = maxV.X - minV.X, maxV.Y - minV.Y
		local side = math.max(w, h)
		local ox, oy = (side - w) // 2, (side - h) // 2
		local x, y = minV.X - ox, minV.Y - oy
		local out
		if x >= 0 and y >= 0 and x + side <= captureSize.X and y + side <= captureSize.Y then
			out = ImageOps.crop(frames[1], Vector2.new(x, y), Vector2.new(x + side, y + side))
		else
			out = AssetService:CreateEditableImage({ Size = Vector2.new(side, side) })
			out:WritePixelsBuffer(
				Vector2.new(ox, oy),
				Vector2.new(w, h),
				frames[1]:ReadPixelsBuffer(minV, Vector2.new(w, h))
			)
		end
		log(string.format(
			"oneshot capture %dx%d crop %dx%d square %d",
			captureSize.X,
			captureSize.Y,
			w,
			h,
			side
		))
		return out, 1, 1, side, {
			capture = captureSize,
			crop = Vector2.new(w, h),
			cell = side,
		}
	end

	if n ~= GRID_FRAMES then
		error(string.format("expected %d frames for 5×5 sheet, got %d", GRID_FRAMES, n))
	end

	local minV, maxV = ImageOps.unionBounds(frames)
	if not minV then
		error("no opaque pixels after matte")
	end
	minV, maxV = padBounds(minV, maxV)
	local cropSize = maxV - minV

	local area, full = cropSize.X * cropSize.Y, captureSize.X * captureSize.Y
	if area > full * 0.85 then
		error(string.format("autocrop nearly full frame (%dx%d of %dx%d)", cropSize.X, cropSize.Y, captureSize.X, captureSize.Y))
	end

	log(string.format(
		"pack %dx%d crop %dx%d cell %d scale %.2f",
		captureSize.X,
		captureSize.Y,
		cropSize.X,
		cropSize.Y,
		cs,
		math.min(cs / cropSize.X, cs / cropSize.Y)
	))

	local sheet = AssetService:CreateEditableImage({ Size = Vector2.new(GRID_COLS * cs, GRID_ROWS * cs) })
	local cellSz = Vector2.new(cs, cs)
	for i, img in frames do
		local cropped = ImageOps.crop(img, minV, maxV)
		local cell = ImageOps.fitCell(cropped, cs)
		cropped:Destroy()
		local col = (i - 1) % GRID_COLS
		local row = (i - 1) // GRID_COLS
		sheet:WritePixelsBuffer(Vector2.new(col * cs, row * cs), cellSz, cell:ReadPixelsBuffer(Vector2.zero, cellSz))
		cell:Destroy()
	end

	return sheet, GRID_COLS, GRID_ROWS, cs, { capture = captureSize, crop = cropSize, cell = cs }
end

return ImageOps
