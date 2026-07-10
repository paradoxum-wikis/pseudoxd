local AssetService = game:GetService("AssetService")
local Selection = game:GetService("Selection")
local StarterGui = game:GetService("StarterGui")

local Export = {}
local quadTemplate

local function getQuad()
	if quadTemplate then
		return quadTemplate:Clone()
	end

	local editMesh = AssetService:CreateEditableMesh({ FixedSize = false })
	local v0 = editMesh:AddVertex(Vector3.new(-0.5, 0.5, 0))
	local v1 = editMesh:AddVertex(Vector3.new(0.5, 0.5, 0))
	local v2 = editMesh:AddVertex(Vector3.new(0.5, -0.5, 0))
	local v3 = editMesh:AddVertex(Vector3.new(-0.5, -0.5, 0))
	local n = Vector3.new(0, 0, -1)
	local n0 = editMesh:AddNormal(n)
	local n1 = editMesh:AddNormal(n)
	local n2 = editMesh:AddNormal(n)
	local n3 = editMesh:AddNormal(n)
	local uv0 = editMesh:AddUV(Vector2.new(1, 0))
	local uv1 = editMesh:AddUV(Vector2.new(0, 0))
	local uv2 = editMesh:AddUV(Vector2.new(0, 1))
	local uv3 = editMesh:AddUV(Vector2.new(1, 1))
	local f0 = editMesh:AddTriangle(v0, v1, v2)
	local f1 = editMesh:AddTriangle(v0, v2, v3)
	editMesh:SetFaceNormals(f0, { n0, n1, n2 })
	editMesh:SetFaceUVs(f0, { uv0, uv1, uv2 })
	editMesh:SetFaceNormals(f1, { n0, n2, n3 })
	editMesh:SetFaceUVs(f1, { uv0, uv2, uv3 })

	local fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(editMesh), { FixedSize = true })
	editMesh:Destroy()
	local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(fixed))
	fixed:Destroy()
	meshPart.Anchored = true
	meshPart.CanCollide = false
	meshPart.CanTouch = false
	meshPart.CanQuery = false
	meshPart.Size = Vector3.new(1, 1, 0.05)
	quadTemplate = meshPart
	return meshPart:Clone()
end

function Export.outputFolder(name)
	local folder = StarterGui:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = StarterGui
	end
	return folder
end

function Export.toMeshPart(editImage, name, parent)
	local part = getQuad()
	part.Name = name or "capture"
	part.TextureContent = Content.fromObject(editImage)
	part.Size = Vector3.new(editImage.Size.X / editImage.Size.Y, 1, 0.05)
	part.Parent = parent
	Selection:Set({ part })
	return part
end

return Export
