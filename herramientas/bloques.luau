-- Edit: crea ReplicatedStorage.PersonasNuevas con avatares clásicos de bloques (R15, cara sonriente, colores lisos)
-- Se ejecuta en la barra de comandos de Studio. Necesita antes una copia de los antiguos en ServerStorage.PersonasAntiguas.
local P=game:GetService("Players") local RS=game.ReplicatedStorage
local old=RS:FindFirstChild("PersonasNuevas") if old then old:Destroy() end
local folder=Instance.new("Folder") folder.Name="PersonasNuevas" folder.Parent=RS
local rgb=Color3.fromRGB
local Y,L,M,B=rgb(245,205,48),rgb(255,204,153),rgb(204,142,105),rgb(124,84,58)
-- nombre, piel, camiseta, mangas (nil = manga corta), pantalón, pelo
local LIST={
 {"Ana",L,rgb(226,60,60),nil,rgb(40,64,120),301819845}, {"Leo",Y,rgb(13,105,172),nil,rgb(75,151,75),301819154},
 {"Marta",M,rgb(255,150,40),rgb(255,150,40),rgb(60,60,72),6494077172}, {"Hugo",B,rgb(70,180,90),nil,rgb(150,110,70),301819935},
 {"Noa",L,rgb(150,90,210),rgb(150,90,210),rgb(40,44,60),301819845}, {"Dani",M,rgb(250,210,60),nil,rgb(30,90,170),301819845},
 {"Sofia",B,rgb(255,120,170),nil,rgb(245,245,245),6494077172}, {"Iker",L,rgb(40,44,56),rgb(40,44,56),rgb(170,40,44),6445270994},
 {"Lola",Y,rgb(60,190,200),rgb(60,190,200),rgb(90,60,130),301819020}, {"Pau",M,rgb(245,245,245),nil,rgb(226,60,60),301819154},
 {"Vera",L,rgb(120,200,70),nil,rgb(70,50,40),6494077172}, {"Max",B,rgb(240,240,245),rgb(226,60,60),rgb(30,40,80),301819845},
 {"Paco",L,rgb(245,245,245),nil,rgb(60,60,72),301819845}, {"Rosa",M,rgb(255,130,30),rgb(255,120,170),rgb(50,50,60),301819020},
 {"Obrero1",L,rgb(255,130,30),rgb(40,80,150),rgb(40,64,120)}, {"Obrero2",M,rgb(255,130,30),rgb(235,235,235),rgb(50,50,60)}, {"Obrero3",B,rgb(255,130,30),rgb(200,50,45),rgb(90,70,50)},
}
local olds=game.ServerStorage.PersonasAntiguas
local o={}
for i,c in LIST do
 local d=Instance.new("HumanoidDescription")
 d.HeadColor=c[2] d.TorsoColor=c[3] d.LeftArmColor=c[4] or c[2] d.RightArmColor=c[4] or c[2] d.LeftLegColor=c[5] d.RightLegColor=c[5]
 if c[6] then d.HairAccessory=tostring(c[6]) end
 local m=P:CreateHumanoidModelFromDescriptionAsync(d,Enum.HumanoidRigType.R15)
 m.Name=c[1]
 for _,x in m:GetDescendants() do if x:IsA("LuaSourceContainer") or x:IsA("Sound") then x:Destroy() end end
 -- La sonrisa clásica en vez de la cara seria de serie
 -- (la cabeza de serie queda invisible: lleva los huesos, el cuello y el pelo)
 local hd=m.Head hd.Transparency=1
 for _,x in hd:GetChildren() do if x:IsA("FaceControls") or x:IsA("WrapTarget") then x:Destroy() end end
 local k=Instance.new("Part") k.Name="Cabeza" k.Size=Vector3.new(2,1,1) k.Color=c[2] k.Material=Enum.Material.SmoothPlastic k.CanCollide=false k.CanQuery=false k.CanTouch=false k.Massless=true
 local sm=Instance.new("SpecialMesh") sm.MeshType=Enum.MeshType.Head sm.Scale=Vector3.new(1.22,1.18,1.22) sm.Parent=k
 local fc=Instance.new("Decal") fc.Name="face" fc.Texture="rbxasset://textures/face.png" fc.Face=Enum.NormalId.Front fc.Parent=k
 k.CFrame=hd.CFrame
 local kw=Instance.new("WeldConstraint") kw.Part0=hd kw.Part1=k kw.Parent=k k.Parent=m
 -- manga corta y manos: la mano siempre de color piel, zapatos oscuros
 m.LeftHand.Color=c[2] m.RightHand.Color=c[2]
 for _,n in {"LeftFoot","RightFoot"} do m[n].Color=rgb(50,50,58) end
 if not c[4] then for _,n in {"LeftUpperArm","RightUpperArm"} do m[n].Color=c[3] end end
 m.HumanoidRootPart.Anchored=true m.Parent=folder
 if c[1]=="Paco" or c[1]=="Rosa" then m:SetAttribute("Tendero",true) end
 if c[1]=="Paco" then
  local t=m.UpperTorso local p=Instance.new("Part") p.Name="Delantal" p.Size=Vector3.new(1.5,2.1,.08) p.Color=rgb(190,45,40) p.CFrame=t.CFrame*CFrame.new(0,-.45,-t.Size.Z/2-.05)
  p.CanCollide=false p.CanQuery=false p.CanTouch=false p.Massless=true local w=Instance.new("WeldConstraint") w.Part0=t w.Part1=p w.Parent=p p.Parent=m
 end
 if c[1]:find("Obrero") or c[1]=="Rosa" then
  local function weld(p,part) p.Anchored=false p.CanCollide=false p.CanQuery=false p.CanTouch=false p.Massless=true local w=Instance.new("WeldConstraint") w.Part0=part w.Part1=p w.Parent=p p.Parent=m end
  local src=olds.Obrero1:FindFirstChild("Casco")
  local h,t=m.Head,m.UpperTorso
  if c[1]~="Rosa" then
  local s=src:Clone() for _,j in s:GetChildren() do if j:IsA("JointInstance") or j:IsA("WeldConstraint") then j:Destroy() end end
  s.Size=Vector3.new(1.45,0.95,1.75) s.CFrame=h.CFrame*CFrame.new(0,0.46,-0.06) weld(s,h) end
  -- Tiras reflectantes del chaleco
  for _,q in {{Vector3.new(t.Size.X+.06,.2,t.Size.Z+.06),CFrame.new(0,-.25,0)},{Vector3.new(.22,t.Size.Y*.98,t.Size.Z+.06),CFrame.new(-.55,0,0)},{Vector3.new(.22,t.Size.Y*.98,t.Size.Z+.06),CFrame.new(.55,0,0)}} do
   local p=Instance.new("Part") p.Name="Reflectante" p.Size=q[1] p.Color=rgb(255,235,90) p.Material=Enum.Material.SmoothPlastic p.CFrame=t.CFrame*q[2] weld(p,t) end
 end
 if not m.Humanoid:FindFirstChildOfClass("Animator") then Instance.new("Animator").Parent=m.Humanoid end
 local face=m.Head:FindFirstChildOfClass("Decal") local n,j=0,"" for _,x in m:GetDescendants() do if x:IsA("BasePart") then n+=1 end if x:IsA("Motor6D") or x:IsA("AnimationConstraint") then j=x.ClassName end end
 table.insert(o,string.format("%s %s piezas %d %s cara %s cabeza %s hip %.2f",m.Name,tostring(m:GetExtentsSize()),n,j,face and face.Texture or "?",tostring(m.Head.Size),m.Humanoid.HipHeight))
end
-- copia temporal para la foto
local t=Instance.new("Model") t.Name="FotoTemporal" t.Parent=workspace
if FOTO then for i,m in folder:GetChildren() do local x=m:Clone() x:PivotTo(CFrame.new(-100+((i-1)%8)*4,3+500,-60-math.floor((i-1)/8)*6)*CFrame.Angles(0,math.pi,0)) x.Parent=t end else t:Destroy() folder.Parent=nil RS.Personas:Destroy() folder.Name="Personas" folder.Parent=RS end
return table.concat(o,"\n")
