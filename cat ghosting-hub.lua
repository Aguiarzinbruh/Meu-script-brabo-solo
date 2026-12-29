-- cat ghosting-hub | Painel QA atualizado
-- Uso autorizado em ambiente de testes.
-- Chamadas verificadas em gravações; não tenta contornar rejeições do servidor.
-- Compras/libertação desativadas onde o catálogo ou proteção não for confirmável.
local RS=game:GetService("ReplicatedStorage")
local player=game:GetService("Players").LocalPlayer
local pg=player:WaitForChild("PlayerGui")
local R=RS:WaitForChild("Remotes")
local spirit=R:WaitForChild("SpiritAction")
local dojo=R:WaitForChild("DojoAction")
local buy=R:WaitForChild("BuySeed")
for _,name in ipairs({"PainelQAIntegrado","cat ghosting-hub"}) do
    local old=pg:FindFirstChild(name)
    if old then old:Destroy() end
end
local alive=true
local active={egg=false,release=false,dojo=false,seed=false,jump=false}
local pickedRarities,pickedSeeds={},{}
local rarities={"Comum","Incomum","Raro","Épico","Lendário","Mítico","Divino","Secreto","Mitológico"}
local seedNames={"Bambu do Trovão","Tachibana Eterna","Árvore Fuso"}
local seedIDs,spiritRarities={},{}
local eggs={{id="CelestialEgg",name="Ovo Celestial"}}
local eggIndex=1
local confirmUntil=0
local alias={common="Comum",uncommon="Incomum",rare="Raro",epic="Épico",
legendary="Lendário",mythic="Mítico",mythical="Mítico",divine="Divino",secret="Secreto",
mythological="Mitológico",epico="Épico",lendario="Lendário",mitico="Mítico",mitologico="Mitológico"}
for _,r in ipairs(rarities) do alias[r:lower()]=r end
local function rarity(v)
    if type(v)=="string" then return alias[v:lower()] end
end
local function field(t,...)
    for _,k in ipairs({...}) do if t[k]~=nil then return t[k] end end
end
local function walk(root,callback)
    local seen,count={},0
    local function visit(t,key,parent,depth)
        if type(t)~="table" or seen[t] or depth>6 or count>=5000 then return end
        seen[t]=true; count+=1
        callback(t,key,parent)
        for k,v in pairs(t) do if type(v)=="table" then visit(v,k,t,depth+1) end end
    end
    visit(root,nil,nil,0)
end
local function rememberRarity(id,r)
    if type(id)~="string" or not r then return end
    if spiritRarities[id]==nil then spiritRarities[id]=r
    elseif spiritRarities[id]~=r then spiritRarities[id]=false end
end
local function selected(t)
    for _,v in pairs(t) do if v then return true end end
    return false
end
local function count(t)
    local n=0; for _,v in pairs(t) do if v then n+=1 end end; return n
end
local function request(remote,...)
    local a=table.pack(pcall(remote.InvokeServer,remote,...))
    if not a[1] then return nil,"Erro de comunicação." end
    local v=a[2]
    if v==false or (type(v)=="table" and (v.ok==false or v.success==false)) then
        return nil,"Servidor recusou a solicitação."
    end
    return a
end
local function stateFrom(a)
    if not a then return end
    for i=2,a.n do
        local v=a[i]
        if type(v)=="table" then
            if type(v.spirits)=="table" then return v end
            if type(v.state)=="table" and type(v.state.spirits)=="table" then return v.state end
            if type(v.data)=="table" and type(v.data.spirits)=="table" then return v.data end
        end
    end
end
local function getOp(a)
    if not a then return end
    for i=2,a.n do
        local v=a[i]
        if type(v)=="table" then v=v.op end
        if type(v)=="number" and v>0 and v<math.huge and v%1==0 then return v end
    end
end
-- Somente Arco-íris: um interruptor independente por raridade.
local keepRainbow={}
for _,r in ipairs(rarities) do keepRainbow[r]=false end
local releaseRevision=0
local function pauseRelease()
    releaseRevision+=1
    active.release=false
    confirmUntil=0
end
local passiveAliases={}
local catalogLabels={}
local rainbowConfirmed=false
local function normalizePassive(v)
    if type(v)~="string" and type(v)~="number" then return nil end
    local s=tostring(v):lower()
    for a,b in pairs({["á"]="a",["à"]="a",["ã"]="a",["â"]="a",["é"]="e",
        ["ê"]="e",["í"]="i",["ó"]="o",["ô"]="o",["õ"]="o",["ú"]="u",["ç"]="c",
        ["Á"]="a",["À"]="a",["Ã"]="a",["Â"]="a",["É"]="e",["Ê"]="e",
        ["Í"]="i",["Ó"]="o",["Ô"]="o",["Õ"]="o",["Ú"]="u",["Ç"]="c"}) do
        s=s:gsub(a,b)
    end
    return (s:gsub("[^%w]",""))
end
local function labelKey(v)
    local k=normalizePassive(v)
    if not k then return nil end
    if k=="arcoiris" or k=="rainbow" then return "rainbow" end
    if type(v)=="string" and (v=="" or k=="none" or k=="normal" or k=="nopassive"
        or k=="sempassiva" or k=="semtrait" or k=="nenhuma") then return "" end
    if k=="" then return nil end
    return k
end
local function canonicalPassive(v)
    local k=labelKey(v)
    -- Não permite que um catálogo sobrescreva o significado de "Rainbow".
    if k=="rainbow" or k=="" then return k end
    local raw=normalizePassive(v)
    if not raw or raw=="" then return nil end
    if passiveAliases[raw]~=nil then
        return passiveAliases[raw] or nil
    end
    if type(v)=="number" or raw:match("^%d+$") then return nil end
    return k
end
local function loadPassiveCatalog(cfg)
    passiveAliases={}
    catalogLabels={}
    rainbowConfirmed=false
    local function register(id,label)
        local key=labelKey(label)
        if not key then return end
        catalogLabels[key]=true
        if key=="rainbow" then rainbowConfirmed=true end
        local raw=normalizePassive(id)
        if raw and raw~="" then
            if passiveAliases[raw]==nil then passiveAliases[raw]=key
            elseif passiveAliases[raw]~=key then passiveAliases[raw]=false end
        end
    end
    for _,name in ipairs({"PassivesById","Passives","SpiritPassivesById","SpiritPassives","TraitsById","Traits","MutationsById","Mutations"}) do
        local entries=cfg[name]
        if type(entries)=="table" then
            for id,entry in pairs(entries) do
                if type(entry)=="table" then
                    local label=field(entry,"name","Name","displayName","label")
                    if type(label)=="string" then
                        local explicitId=field(entry,"id","Id","key")
                        if explicitId~=nil then register(explicitId,label) end
                        if type(id)=="string" or (type(id)=="number" and name:sub(-4)=="ById") then
                            register(id,label)
                        else register(label,label) end
                    end
                elseif type(entry)=="string" then
                    if type(id)=="string" or (type(id)=="number" and name:sub(-4)=="ById") then
                        register(id,entry)
                    else register(entry,entry) end
                end
            end
        end
    end
end
local passiveFields={"passive","Passive","passives","Passives","passiveId","passiveID","passiveIds","passiveName","passiveKey",
    "passiva","passivas","trait","traits","Trait","Traits","traitId","traitIds","mutation","mutations","mutationId"}
local rainbowFields={"rainbow","Rainbow","isRainbow","IsRainbow","is_rainbow","arcoIris"}
-- Resultado: true (Arco-íris), false (sem Arco-íris), nil (não confirmado).
local function readRainbow(s)
    local hasRainbow,found,valid=false,false,true
    local pending={}
    local function parse(v,depth,named)
        if depth>3 then return false end
        if v==false then return true end
        if type(v)=="string" or type(v)=="number" then
            local k=canonicalPassive(v)
            if k==nil then return false end
            if k=="rainbow" then
                hasRainbow=true
                rainbowConfirmed=true
            elseif k~="" and not catalogLabels[k] and not named then
                -- Uma chave interna desconhecida só é tratada como outra passiva
                -- após a identidade de Rainbow estar confirmada.
                pending[k]=true
            end
            return true
        end
        if type(v)~="table" then return false end
        if next(v)==nil then return true end
        local label=field(v,"name","Name","displayName","label")
        local id=field(v,"id","Id","key","passiveId","traitId")
        if type(label)=="string" then
            -- Se o nome for legível, ele é suficiente. Uma identidade que também
            -- indique Rainbow, porém, deve ser preservada por segurança.
            if id~=nil and canonicalPassive(id)=="rainbow" then
                hasRainbow=true
                rainbowConfirmed=true
            end
            return parse(label,depth+1,true)
        end
        if type(id)=="string" or type(id)=="number" then return parse(id,depth+1,false) end
        local all=true
        for k,value in pairs(v) do
            if type(k)=="number" then
                if not parse(value,depth+1,false) then all=false end
            elseif type(k)=="string" and type(value)=="boolean" then
                if value and not parse(k,depth+1,false) then all=false end
            else all=false end
        end
        return all
    end
    for _,name in ipairs(rainbowFields) do
        if s[name]~=nil then
            found=true
            if type(s[name])~="boolean" then valid=false
            elseif s[name] then
                hasRainbow=true
                rainbowConfirmed=true
            end
        end
    end
    for _,name in ipairs(passiveFields) do
        if s[name]~=nil then
            found=true
            if not parse(s[name],0,name=="passiveName") then valid=false end
        end
    end
    if hasRainbow then return true end
    if not found or not valid then return nil end
    if not rainbowConfirmed and next(pending)~=nil then return nil end
    return false
end
local function passiveProtected(r,s)
    if not keepRainbow[r] then return false end
    local rainbow=readRainbow(s)
    if rainbow==true then return true,"match" end
    if rainbow==nil then return true,"unknown" end
    return false
end

local function create(class,props,parent)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
    o.Parent=parent
    return o
end
local function round(o,radius)
    create("UICorner",{CornerRadius=UDim.new(0,radius or 10)},o)
end
local dark=Color3.fromRGB(32,28,39)
local headerColor=Color3.fromRGB(49,34,50)
local surface=Color3.fromRGB(22,20,28)
local green=Color3.fromRGB(23,80,61)
local pink=Color3.fromRGB(255,153,205)
local white=Color3.fromRGB(250,241,255)
local muted=Color3.fromRGB(232,223,233)
local bodyFont=Enum.Font.GothamMedium
local titleFont=Enum.Font.FredokaOne
local gui=create("ScreenGui",{Name="cat ghosting-hub",DisplayOrder=100,ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling},pg)
gui.Destroying:Connect(function()
    alive=false
    for k in pairs(active) do active[k]=false end
end)
local panel=create("Frame",{
    Size=UDim2.new(0.87,0,0.88,0),AnchorPoint=Vector2.new(1,0.5),
    Position=UDim2.new(1,-10,0.5,0),BackgroundColor3=Color3.fromRGB(18,17,22),
    BorderSizePixel=0,ClipsDescendants=true
},gui)
round(panel,16)
create("UISizeConstraint",{MaxSize=Vector2.new(390,620)},panel)
create("UIStroke",{Color=Color3.fromRGB(255,255,255),Thickness=4,Transparency=0},panel)
local backdrop=create("Frame",{Name="Wallpaper",Size=UDim2.fromScale(1,1),
    BackgroundColor3=Color3.fromRGB(17,17,20),ClipsDescendants=true,BorderSizePixel=0,ZIndex=1},panel)
round(backdrop,15)
local shade=create("Frame",{Name="ContrastShade",Size=UDim2.fromScale(1,1),
    BackgroundColor3=Color3.fromRGB(9,9,12),BackgroundTransparency=0.70,
    BorderSizePixel=0,ZIndex=2},panel)
round(shade,15)
local foreground=create("Frame",{Name="Controls",Size=UDim2.fromScale(1,1),
    BackgroundTransparency=1,ZIndex=3},panel)
local headerShade=create("Frame",{Name="HeaderContrast",Size=UDim2.new(1,-14,0,55),
    Position=UDim2.fromOffset(7,4),BackgroundColor3=Color3.fromRGB(22,16,25),
    BackgroundTransparency=0.42,BorderSizePixel=0,ZIndex=1},foreground)
round(headerShade,11)
local function button(parent,text,size,pos)
    local b=create("TextButton",{
        Size=size,Position=pos or UDim2.new(),Text=text,TextWrapped=true,TextSize=14,
        Font=bodyFont,TextColor3=white,BackgroundColor3=dark,BackgroundTransparency=0.43,BorderSizePixel=0,
        TextStrokeColor3=Color3.fromRGB(0,0,0),TextStrokeTransparency=0.35,
        AutoButtonColor=true
    },parent)
    round(b,9)
    return b
end
local iconBox=create("Frame",{
    Size=UDim2.fromOffset(39,51),Position=UDim2.fromOffset(10,6),
    BackgroundColor3=headerColor,BorderSizePixel=0,ClipsDescendants=true,ZIndex=2
},foreground)
round(iconBox,8)
-- A foto enviada está embutida neste arquivo; não depende de uma URL externa.
local photoPNG="89504e470d0a1a0a0000000d49484452000000460000006008030000009705f49d00000180504c544505040b0a08142c1e19714c30150c1b5b2c29af733917121c1812251a15250d1317182c30885932986534ca8644304a4f374756322c365656676f8b949896a895aab1a7a6b8c27d3ad0873c4c3531b0adb3f4fafde5e6e9dbe2e9b5c8d04857675666776d71886f6a734846588f8c95e6ebf3dc9144d68b42ecf4fad5d6d8d6d9e6c6c6d8262637e2974be79644ccaa95b9a898d69971cdd1e1bcbbd1f0973df5a857faa347a7d1a770acad99cdd5d0ced324162b4f6b73291934594235ecaf6fe6b190cd94ac2a3745d661a4d39b96363549aeb0c5564957c7c6c7dcc98cc5b8cc9096ada998aed7a59be5b7aeb6b6caf39d45aa669448375532595c37344e372844311b37abaac2578c92d8c4b5d1b1adb869beb18f8e53494e4a334debccb9534f6a8a778b69556f5874866a5256e0a2c83122415e355d6f5c80e2dce2f6eeebeed4c98b6e70c99390a97878d8746da3837c975c5f7398a674c3ca882b5da1a9c922413e4a837cfdead4fce4cbfcefd754b7a2d2eaedec979fe4c376fea03dbcdbbab7000012ec4944415458c355998743da6abbc0019151410823858404121246822850acac6a95252b2e04523658ab80a7d2f65cf1daf65fbfcf1b6cbfefbeed69a9077e79f67851a9542ab54ab3a155a9e16cea346abd56ab566bf506e39b376fb694f3e6ff1f157aeb1b3dbc0f1db57254ca0fd526337c5ebdb1addb048446b3a131188d16ab65eb0f47799bf2ce3798cdee70e236bdf115a44628954683de627eab33e974db2e976b03fdbded366cbd21480f453bed5e04b3f8189f8ff563368ee64992e4490e9e6330e8d728c0bc319b37359b00080403aed7a3d3698c5b069c544e88a28930cff354880c79d00f04911605c618310248bf0681529a207c703b1808ec04a2d1ddbddd582cb66d3644b6b6ec64081d05c5c785785ce0e1052f2612a228f814cc1f8190bee6a02b088477d1e4fefefb83542a9e8e99f499c856161e0f04f4d15088e2299e17a8100514c0c4bd5b914c0e7e190d5a2d80c04d1f022e80240f8f3e1e25df3b9db4908ebd3563c7c79638c28026080616f19021212e8a8a34a23512c9180c061007c3148cc60c82ec1f7d3c3939c91fd2344e7b1231972e5238b63815713ca00ac9c30b1e5e080a2621162dc7053f5b626c0eb65cd01af5208d2e0a9413e59cd274bc522cc65ca6ccb1d5620763a00f8330214539c0adc589578fad442d5d23588f235c0099546ad30e60ea6b4c43922a62118fb9b6cd1fb063af28f0e09cd01aa388f42a4e9c018c3fcc71365bc1e6074babcc403953a4393fcf1f899224566a3bae6dd75b9ddb5a14e242e8d55faf5ea310a622662d056fc17f51c8f9736020a3511508ee44cfce92c830c9fd431138526d27e8dad66d582eab8248ad25f98b0921ad2ac54babf5cadf641d44fa22779d01cc2698e6ddfe6103202054a552a9b5f6768241d7078b37db16e3fc2be6f58fb556a2f3f2d2eaf5db389608977239248d5abf113dec94e5c37d3847c556abf6a9bbe3d2f5bc593845ea558cbfd2285a8989acd7ebf3fa39062bf5334d0c307ab5293aa0d204710498e4d1eeee9e636f27b031841cca66715e891c458cbf5a21b5ec5e9fcf0bf2f44a25074b18332a881d5d3a5d768c6a8d2412683f994c065c1f86639f6fd2463a918aa7ff72420252abd86e7335c25166d304e76733399046b3dda10976f4f1e35ab1b3a82b10980e87e3b1cf8982e68f3621941440f528a1ecb43bb8b2a3c6726ca9efbfbe068cd97528ef8dce6f6ab59b2344899a36cca6d2783c66e29e751ca743eb5c570288a7043121d25586659871a9f0f9f375ee3aa752bbcde6b73b87f58f3737f0bb913c8bbedbb8bded97be7cf952e529f474a6e76741aab09de50414cc085311abcc7878814e1338399556a3de8452814080b9397a1735bbc76380300c8d1292b261259b452049d6dfb3d8ca48374f1cc471325fc6c312c2341106ea85c6b4bd0d499e3c02d2a16bc7740b0a01c5ce8bf029d662b3612c28c361b67189a548520c2b5ad90133fc0f062a8f69dba583ffdeed1cc682c1a069bcc6e0649ae3ee6c050cb321e578162b8d7b128f131ecf1fad00d35f2ba5374025376fe630b74929a2018419d53886a1f8bb7b7926cf59ceb34e07c774cadda5d3e45aab16a328d57cc5e835667726d36c5eb95ddbdb419de9edc6b82650228e93c25d599ecd66777721a5e4909e193af71e0f8f3012606e11a6790d9ed26b35994c241269fa0b3aa04c87a55e8d8c0ba07ca8ece010667637ebcaf94597ece6678d992cdff30a268194f22b98b56d3291cf9f9b850beb46f0ed8709c338482a1e921292b3ecb9bf034838bc88c51efef97ab7e802136a15c5231b17c155bee145e10fc69889349b852bbfd7afdbf032133b0ff10e18fa8022cbe590a792ee2ef28bc7d8221faea4c31ecf7d580069a44a956118c05cfdc54422c7c75756bfcff7c1eb9bd8e3502979c0249c34c539216889d1e2e82896afd71f2b82073202ba2028e55c2eed93c9f0ea4ad1ea1553b05a01919d4cda346a4a242f41801d7c73723819e61cf3c745a3b1f8bef9502178d43145e87807742551f579af144e4e65306e813008e39db4db6d27f85610480a303fbea51c5c1507d47cf3f6f1f1fbf7efddbd79196a3c9b12441035218855bf8289e45446c058e05c7ab3805942a0f1224f0aa8897c733aaad5a5dd517370e3dbdbef8fa3da1e87171302e3147ea4784112e2091fc24472199511357aab25eb2c87c369a7888411a14f272451fa46c78bce94b356ad3ab81110718783e3e01f0ee7b714727a9c179d566ba1099d4f85060fcba5e35e2905f7288345c8432a511413297049ebe087e4a83ec41e1ce8707660e138fe8d2205283ba17882b15c1dbf62feb510e4fd3dc4c7ba418aa8e3230c4d85e22d272db5f0f9dbaf2084036f39ab09494a14e3215284e001c171ebf1f1f1ab341c79ef71b6ffc7c92b455224d71811ba8b24c173c584638ee3c596d3994a152112a4040f0624e374087294419808c25cdedddf7397593b8530bc18473525d1aa8809de4357c2245fa144d08048d3744a0889c584043d302e80fd0096007122912d84b193f7c4e5a5dda374132ac12b7fb620f9780a12804c77a10a927c9a0a81d2a4d09290d6c89b12c4bb54612358c48830309dd92f97689e8222194f2098200146a43cdde90c02252c9365883b34e790f196048f13e2002c52249f48e0858882f9b74c96b360973849e1a013f2f91a53097f9d4ed330e084e550ddb377b707af49b125024df4200c7a6a51f465d6188f67daa6488a2213d590901010262eb560b6184de75339e429cf64bedea9cfbadd3449268a60194a443360118924257018df0063e1e67dc8013114fa51a5e2c83448b516a4033b9dcf07e130dfe99061f969afd7ed84ca12a8472237000160c8a530dc224c6f3a2d4338919e6a153a19f91713e7a6d3a92c9785c680f70c56f3e9d759fa0187e0e4695eb11f7a2f78ce01f30d28c54e39b009b8a7ea1412e8392184294a223765a7dd815899cda8ceaa3b9fcfe5c503014d2ffe6a3f0985995414fd6a244d69ea21e3501c42ce785c42731a9850c1d4dc3d77b7dc929f669d950c0a4ebf2eba61908056ec27248a681a4cb4444eab8a4ca7bd3988b96ef309703789439049780bc2b5e4c61e6bf2d3f3409e819d1ea60f0b3984f236b4c6b4c0e3bc884b8902601ea75302d25119101575abc5574ca28bced7af72439ef77be8798b3000d631813042a8082e2f8a9c6acb329dbadd3568cdc88fc8877c15e75f31bb8dc1f357b77bbe37c730b7db8d4d09f8382579c8b5e8b820401b4201af8a448033a55128c0ff40efe0ab92220d340779f5f424b3bdf90aa4c1306cfa9046c224d6a3a940e371c86301ac28a9a012971e590f746612ad0328e0a14088520dd9a6f204e7e1ab3c6bd417dd07b00c8402859ca92855692113c4ab90f54a11f55b9c048b2a8214471e2343455a722898e7a7a74177f53c6be4f3f9c5620126c5216395f90bd9268168d5d62b26726cb15ec621588a420aca23993aa08b50e424a9fcfcb45acde077a38e3032844c551295c10b15a622789c17962d1c618ca833f8bd550a7a98b83c1048fae05ba2e870107271f6bc5aad067f30bba0f18f654b40a691cb248cd0909c344d8b0ca360225801264b7bb55ab47bb34532ec5ce24407da77050933f88b91e983d08f031c6d21a1dd073e5d945a4532950a898e884a0fbd1730d03361f4842115ca97076f576564dc6784a937008530f9fcdeffd2f45254169a3d7b2a5d4cb40e5e183b192f622a3dcc13b948b3e0b7f9609fb479bd5cf89e68739de7d57f30b3415dc1c80707220e95269c267f1c38a1964855ba9781dc33226932b91c56b8401c9fcde6e5eeef89f9eca33c7bc5ac1461144cc37950a46132edee91745b4c40bcd4d83eec65b04f698193cb5d37fbfed2d0661bdabc76a8ef9dc6c9090abd3565f60753af2c975023b92e47c1b86097243ce1cf646093068c569fc95d03a67f715102920f6c43cc602f7a1c3c01e0bf29a0d5b25d2497ed25b47a12bf722438269753380a2683a48173511afa18260cc3d9c9c9f7c7afb3a781dc190c144abd81ac2c57dbf6258c1d930945321743ae89b656c068ff608003c3e910e69b361d9e3d37cebf9fe7bf7606725ddecd2f409dd9acb1383fefb2409820a7c6053f0ca130f56500a3d5fe51eafabadff783d727f6a5b303d17ffefd61b078e88208489f3afce4e4fcf6b15b9a200c6c410c7b01e237154ce6551a4441e2a0e0014e07ea14ec8cabc6a23b7de882468bfaacb30b03ce637d0ab135b10d87ca44ac6010e7bfa579f5153bb183ab1b0833cbe7a71a77fff1e1018a17a8747ebe6047a0120ca07e3f5a17fa7d45abbf4aad6d038e1aae31cf0ae6a9917f802ad355d2126c3c6874598e9900e6f6e2f6a20f0b4affb38231224c463171bf5f1ade964a63a6cdad146916e0eafa62da9f0323966f0c66b3d5ac3b5a72ca8c7f0b980bc0f4d7363640f869b5460308d36447636e0818e76af57ca360568dfc39d75d2c0edf7e7d5a950979d01dd9abf62fc30b377090307f8c0318ad7fdc679bd7fde678c470439fbded7c5a3dff3c39a9833472be6befc2281bdb7d2e97d35cbdcedaed7666dc3799fa08d3c4dc8a710c107e9883a6cbfd1c60b8113b723013a4d41ad391178ec9631dfad4e05966b851bdce31f61160cc415313289b3a136c761974d561246cec0bc782cdc768ba63c0a37bcf2b74d1b01a743a0b82cdcd9f56d0203e8ec7e07b98cc992f5ffa6f8301dde686693bb88d5de7f4668d5aa52fb0f40b1e1e71a3eb5b86b3d92070a6f2f3470533e8741ddd520fb6a1e7e79b8fe7f97a77026bdf97e1066c5dd1e8bb77b03699736e9d0e1c9e5117e8979717e9be32eef7c1098029f5f69ec02fab4667b0a8e5ebecb4d4e3ba3737f369df67877d637c6b8aa26b2358e2623b419d2b60d2ea557a0ce35e422f61cfbd876324f602b66f5baf37ef4091f808b9b0979f713dacdfefb1e3eb5c9f9920cc85291a8d9e1dfe3cf9e7241f8b06831b6aad4a5d125f42a1178f87b4e9699e61b8499bed4d7bd33944ee68cece1b83ee4357de83757bfac04dd618dd59f42cf9f39fd869ec6723e60a7c5083a732f44b9ca2e214695315c2e917a76fe204cefab8c7bdee2af63003d39ccfebb21d61be8cfbaeb3b3fda3c569aa48bc3f3ddd0960a09441cda6526438c3926595cae19159c084411a9665a1f703103ac4f36a0616ae3bdab0b47d61861b51c0fcdc7d9ffa71933afd1573a1b8516760682609958a80159990bb63df64e9b9ef02032c6b6340aebdd5f3f3eae67c2157970c5a537bdbfb80914fdfa73edda4deff3a54301982fee6243d6f5418ac0d1d5976d826769814efc3e57299c09d53106bde95e58fa3796d89fcd43707a267e88e0630707efd4a464d60e24839f52d1526391556e6a9729a60869336b1be7f84be47c853763e47faf56d4b240c18065d62edff3edc3bedbc7f7f7a7408e6de50a9d4fed4b738e521e5f00bd1dd730cfdb649db7eb7de67a4a54412c0014caf84b28919fad798dfc9ceeee9e0f4d7e921ba1b096caad4b6548a0ea5a15475ff89c5583f4ace361b4618584740bdce1c59a9073f9dd8fa9000a0d3d9efc3f4e97ef2104ef20c38ba0d95b6504dd11e58af77fff9f9330f5516e2efc0d6e3d29e30d75ea2bbd4fb728de3b8251473bf195d7b226f978f942ba3df47b3fdb3fdb76a15345f8e4adfcd3a1d39f6f327a350ec0eae8726bd5e3b2baf8d74272a7baeafa7439864a773f87b1fdd3d2567f78767fb1f54107e4c580887cb304577f3f921c2d8181c877829f527ed6caf8cc4112acbb6dd0ef5defb2188d2e074fff7fe919c3c4b1e8262fb673ab51a365f8c788977c01dc3ee11ebf7fa586c4ce004dbebf9da6d5fbf37270882438681be321c5e99ce14031f1dd55a47bfc134408a467580d1dae238f1c24245b47168a060722582902a4415d6e976bf0707f3c3ab2ca2f44ddb20cdbba47c7373fe494e1efefa05be7a170c98005362734e1c35cde61528556420e52b5205479476cfddebb9a7f66c368beee7dce60028953cacd77e7efc7404c641be3a8b065d4195de002305ebcf352fae6038b17235aeef2e1169a99d459704286046b8237b09902b4c1708ec44a387954fe72727ddf5f51eb83b004550a5d71bd035f475b350285c59bdb0deb2eedeb8669fa05bc8ec04f493a491df7b6905cc870f669d2e18953fd576636bca190abe804983eeb60c30e1440a8566c17ae91dd5d6e6cd7ad16da6f7d251a95488521f612ed00d00866d9e256574b1a7408012ddfea052439fd21bd0dd4be1eaf8d8eaf58f6b78b1c2b159af15985e5864894a6deceefb2c206c737d21b611dc89be83203c53283b26741f0f1874250e1cd8a72d5e3fe6208a15717269b558ac702eb32813dc2587e5f8330c88e802aa997b1b054347c14a705c816dbdfa0fc680a6da638bc5dbc36c4425cd59ad205b0148964b5bafd42b39946d3b87ce75137305d1170a000a04036e8d69438d947a15c78830591be69e1204ba303856c4b358588e1d11b8c31a8944d0280320b76b5ba7d1a1af4782c16d0da49356a55a6380b2b51539fed7c761fd5ec9a6dc174414cebfd970589408d6022b41067d4191316cee9835190d06e38829a05b7f8da382293da3dcb4299ff2413295a69608522083ae64fefdf7524a972ba33efa2246f996c3a8dd341b916068e2dbd850ad2968d8cfac411816616b38c7dab622eb276f291c875019b91146f9aac4a0d76bb406a8beca574a5acd2be6ff00d50f6f0ced21dcb10000000049454e44ae426082"
local photoRGB="201929201929513526513526ad7037513526513526201929605e6a605e6a404949332f45404949404949404949605e6aa09ba2605e6a201929201929201929201929513526ad7037d38a3fe79f5ce79f5cd3a7a1d38a3f20192999b4c3ecf3f8ecf3f8d3d8e5ecf3f8d3d8e5ecf3f8d3d8e5d3d8e5697289201929201929201929201929513526e79f5cd3a7a1af7590ddc2b2b3c5d0e79f5c513526697289ecf3f8ecf3f8ecf3f8ecf3f8ecf3f8d3d8e5b4b6cacdccd5605e6a605e6a605e6a605e6a201929d38a3fe79f5cd3a7a1e79f5cddc2b2b4b6cae79f5cad7037605e6ad3d8e5ecf3f8ecf3f8ecf3f8ecf3f8ecf3f8cdccd5b4b6ca404949605e6a6f8890332f45201929513526d3a7a1d3a7a1e79f5ce79f5cd3a7a1d38a3f605e6a605e6acdccd5ecf3f8ecf3f8ecf3f8ecf3f8ecf3f8d3d8e5b4b6ca697289605e6a6f8890605e6a332f45513526e79f5ca09ba2d3a7a1e79f5cd38a3fad7037605e6a6f8890ecf3f8d3d8e5b4b6caecf3f8b3c5d0ecf3f8ecf3f8cdccd599b4c3697289605e6a4a3552332f45201929ad7037d38a3fe79f5cd3a7a1ad7037605e6a697289b4b6cae7dfda605e6a605e6aecf3f8605e6a6f8890ecf3f8d3d8e5b4b6ca6972894a3552332f45201929201929513526332f45ad7037ad7037605e6ab4b6cab4b6cacdccd5cdccd5ddc2b2e7dfdacdccd5cdccd5d3a7a1cdccd5d3d8e5cdccd56972894a3552332f45201929201929332f45332f45404949605e6ab4b6caecf3f8cdccd599b4c3cdccd5d3d8e5a09ba2e79f5ca09ba2cdccd5ecf3f8d3d8e5b4b6caa09ba2605e6a332f45332f45201929332f45605e6aa09ba299b4c3ecf3f8ecf3f8cdccd599b4c399b4c3a09ba2af75908f6a648f6a64a09ba2b4b6ca99b4c3b3c5d0d3d8e5a09ba2332f45332f452019296f8890cdccd5cdccd5ecf3f8d3d8e5ecf3f8cdccd5cdccd5d3d8e5b3c5d0a09ba2a09ba299b4c399b4c399b4c3b3c5d0ecf3f8d3d8e5cdccd5404949201929332f45cdccd56f8890cdccd5ecf3f8d3d8e5ecf3f8b4b6cacdccd5b4b6cacdccd5e7dfdad3d8e5d3d8e5ecf3f8cdccd5d3d8e5ecf3f8d3d8e5ecf3f86f8890201929404949a09ba2cdccd5ecf3f8b4b6cae7dfdaecf3f8b4b6cab4b6ca8f6a64cdccd5e7dfdae7dfdad3a7a1cdccd5cdccd5ecf3f8ecf3f8d3d8e5ecf3f8b4b6ca332f45332f45a09ba2ecf3f8d3d8e5b4b6caecf3f8ecf3f8b4b6cab4b6ca605e6aa09ba2e7dfdaddc2b28f6a64a09ba2e7dfdad3d8e5ecf3f8cdccd5e7dfdad3d8e56972894049498f6a64ecf3f8ecf3f8cdccd5e7dfdacdccd5b4b6cab4b6cad3a7a1a09ba2a09ba28f6a64513526a09ba2ecf3f8d3d8e5ecf3f8cdccd5cdccd5cdccd5b4b6ca201929404949a09ba2d3d8e5cdccd5ecf3f8d3d8e599b4c399b4c3e7dfdaddc2b2ddc2b2d3a7a1a09ba2d3d8e5b3c5d0ecf3f8ecf3f8cdccd5d3d8e5d3d8e599b4c3201929201929404949a09ba269728999b4c399b4c3b4b6cae7dfdae7dfdaddc2b2e7dfdad3a7a1d3a7a1b3c5d0b3c5d0ecf3f8b4b6cab4b6cab4b6cab3c5d0a09ba22019292019294a3552605e6a4a3552a09ba2cdccd5d3a7a1e7dfdae7dfdae7dfdaddc2b2d3a7a1d3a7a1a09ba2d3d8e5b4b6cab3c5d0b4b6caa09ba2332f45332f45201929201929332f454a3552605e6aa09ba2e7dfdaaf7590d3a7a1ddc2b2ddc2b2d3a7a1ddc2b2af7590a09ba26f8890605e6aa09ba2605e6a332f45201929201929201929201929332f454a3552605e6a6f8890e7dfdaaf7590ddc2b28f6a648f6a64d3a7a1d3a7a1af75908f6a64605e6a605e6a4a35524a3552332f45201929201929201929332f45201929605e6a605e6a6f8890e7dfdaaf7590e7dfdad3a7a18f6a64d3a7a1ddc2b2ddc2b2a09ba26972894a35524a35524a3552332f45201929201929605e6ab4b6ca605e6a605e6a697289605e6addc2b2d3a7a1e7dfdad3a7a18f6a64d3a7a1ddc2b2af7590a09ba26972898f6a64ad7037ad7037ad7037513526513526404949d3d8e5ecf3f88f6a64697289697289605e6aa09ba2a09ba2af7590d3a7a18f6a64af7590605e6a697289697289ad7037e79f5cd3a7a1d3a7a1e79f5c513526605e6ad3d8e5605e6aa09ba2b4b6ca697289a09ba26f8890605e6a605e6a8f6a64e7dfdad3a7a1a09ba2697289605e6ad38a3fe79f5c99b4c3b4b6cae79f5c201929697289d3d8e5a09ba2ddc2b2a09ba2605e6a99b4c3ecf3f8ecf3f8b3c5d0a09ba2605e6a605e6a6f8890605e6aad7037e79f5ce79f5cd3a7a1d3a7a1e79f5cad7037605e6ad3d8e5ddc2b2d3a7a1605e6a605e6a6f8890605e6a605e6aa09ba2ecf3f8cdccd56f8890697289605e6ad38a3fe79f5ce79f5ce79f5ce79f5ce79f5c513526332f45a09ba2605e6a4a3552605e6a605e6aa09ba2a09ba26f8890605e6a605e6a6f88906972894049498f6a64e79f5cd3a7a1d3a7a1e79f5ce79f5ce79f5cd38a3f201929201929332f45332f45605e6aa09ba2605e6a6f8890605e6a605e6aa09ba2605e6a4049494a3552605e6aad7037d3a7a1e79f5ce79f5ce79f5cd38a3f513526201929201929201929404949404949a09ba2a09ba2332f45404949404949605e6a605e6a605e6a201929201929332f45d38a3fd38a3fd38a3fd38a3f513526201929201929201929201929332f45605e6a605e6a332f45201929201929332f45a09ba2b4b6ca332f45201929201929201929513526201929201929513526201929201929"
-- Ambas as fotos são incorporadas. Se o carregamento de assets locais
-- não estiver disponível, o próprio painel monta uma cópia simplificada.
local backgroundPNG="89504e470d0a1a0a0000000d49484452000000e0000000e008030000002df39ad300000057504c54452b2b2b2323233737371717174747475656566767670a0a0a0505050202027777770000008484848b8b8bb7b7b7a8a8a89b9b9bcbcbcbc3c3c3e9e9e9f5f5f5dbdbdbf2f2f2f0f0f0e4e4e4ededed939393f9f9f9d3d3d3df44cd3400005d354944415478da95bd87c2db38cf34aa464aa62552bddfff759e198094ed24ef7efff16693a7b808421b5466d91f8ffcfb9b22fb8f47fefb6d51e02779fefde25c7ef279c8ab727d562e5f7fde2c2f7ebecfd2afe565457a65fc697a83bfaf098f527f5be665195f50caa797f2e065eaf7f8c4322ff2bf1f199f8a271505fffdf94d5555450e52f52df8edff7ee0ad8b4a2ea32cb3ca185c5365f065a6978297f36795b5462f11ef86a71478215fcc67cbcf4bf923d79ff3d9d6d88adfe21df952125837f278e1bfa6b62e7f372f7ed554c53bafca57f3c7a3cecb179ef02aadadeb1a5fc8777cbc8bb6ed6c569a366bf0abba6afff570f15f10e3baace14bdfa5f5217bd7fd90bf8baaaef9b3fa95f9b128dd342fd51b9758175d5bf1257cb4cee2cbe22dd7fd5c61ddb8755db76da8f0a5dd8f69de0d99d9bcf2bc8997583a9bf15fbea8c02598f2adbff93c9a4c892e6da5effffce2858fc78567d695f8795db95fca3abdb6f49dcb6a830fe305be4b737a83ebdbcdbb2c9bf86e75d84d6996f9e8840525d893555d779efcdf19dee074d978f09a5ed5be6dd73a59dc9e62b88ef550029b9c1784a7f156ba42df5f08acabaa7ec7f7e0dbc85779211f581b03fe35cf07f04505687295755953e6c626029d6bffa4953f30b8e44218f0aa0b37bae65d2d67fd2a4b110830a1ddda321be7e3aec82adcb0de5adca2536e932db3b652e1930bc0ffb8c33d883ab6504282ce759aa7c8c19a4f54023287cb16025f19d80719c5bd110a1215ef9a2cc44b0a5735bfbf6a209d5d5765ce550644b9ae6dff434a2dc83222e3b8992ef4e53b1bc7ac29b2b7dcb6fa6d265f94e138e6be2685d509c6b9938fb63d5d551af3164e3c97d03466a18c52a85f66dfe6c8c177165581cf362d445b882a9d69eab28e1c4a64bc85b82683ca54b6fc229ebf2cc9b52a3789b8afbfbaf49752283c80c68b80e00adce9b37719265b67515f9a77714346dd3c1d0369867481328317938b67ef0a632a4b09fb10f82ac3b6adc77ce21273bf250ebea3ade0fd805e148d10f87a570e4a58f016bd544e9bb2a6205046412095f0f5e880f0b029daeec4277f088baaf7a586aa80bc013021460c0a2edeb5be7ad56e0a3086947c5cc13b1f57579a699ac73c9a22bcced9a885a7adce7d1aaab7ea4fbc12d89663de7047a8d15b22b0e41b44ee40f0a265e4fd05bdb5ca807c4251527c28b71024fc2e6f5edf0ca66282046bdcb7ba7d9b964875e72ad7c10a9a3697cbc3eb5c6861b897a5120da045073b2e9f17f7359a2a13f6b8b36b6d0bfa4ed268ab70c0a0bc9bc706c84d99b7799b6c0333733f1c144d8b1a867b99abed0581d9bb8018ea1be0d7b510f8a6dc66702055ab2af445207e86ab07815fe6f29f5a58d90eba4035e6cb615fba36e4efccaf0e56ba89a6e7848bc8c7a1b08ba391285d8fdb758a8482425bd87bf1a2500f85afba9dc9424f3301339344b4c895d17c4625b68376baea60076cfe6a1e1d137f028b5d938bb55102bf94105ca57259e7125d4eb9f94b65070e5ab8cc32830ea96855de05f8887e0e25ee5f230af576f3e17253b8e9f299982250a7e2292cac8afe2cbe258822582db09e07cdccdbec8940b15cd10d80a442eee0abb674c6a2688f1129c4c967555d82e999b5820ade5f5a9e39d130485224302ae49f0f036bd1e6792b4a882bcbfdd9b9fae58ebba8b35ac4b6799be30a397cfdbacdee455b6f4e7513a7fc6b33a7aef0cb9237906bb0703ec1c1dc7f38583c0ebbc92d3eb4e607143474858a6f9441dc09de04f8196b6046dbea9d5e9764b420b7a2e7a3f25116ff25a2201c78009840b5bfecbd855b826d775042a1ef85efd65e5cfd3153e670cb4f954e9152c868d5ca857fd9f1e66da74becd24b8043f483b45cafe80460b2ab5af045010123819f3bf42e8a28a34d65ead2c0205194eaf8727add8a5efce3da5d61bb7fc8a83305785cbc002654fb9b76b15506fc0119cdf3b780301018aadc4e337cdb64c484853e8a27ff6aaba2cbe4a23f04d670a660e14133f3ae8648207047fd8e3702d222be1e249a16cc2c60695ecfeb094e29c6b007a6a60c3742604147fa16345b09039312e22ebbbf9c61a784434eebaccaa37b355330c52bf7d75d9599024cd820739a6ab956e0934016e6b6fba8e0d99ba22b9a08b212814ddd6d30ae2bd00cccb029a388520ea394817155291008da03d86aaa0f81c04b821ef31ce632278be5db7756893321db617a9cb0b08d04266d7cdca2fe5b009903935745a32ea8b8c1c2b2ee8fc341205463caa2dffa0a606d5d6936a8002aa2d151741561c98f956908610e907813a29b4a39a8c623d2404791c90d844f03fb0073d23dc22f2b4b378cb7c93af386382ae02e1f3fc328238a6727da581865596261a740a62b00eb2c6c554ed6e3bfcc1fe0085cbd204955ebfc9c665f7978b663bb08b95f00f04aa023896d95b5e6fd6d660490fa6b3bb6b9039aad255cc2ef0b04491f36158ece0fca88ebb075651eeebec43d904d454df1c713705ff97d957d8514045349db28a23f2e5168a42fc96165f2dcf0ed482040d66df2da2cdb5dc408e60dfb32df266cc0cff345bc86bb47e675275c11a86c0da4ed2d5af22da6089aaef502fc015e8b0466b6f8f80258192b8805ead451098bf7c74a42fd4026948ea83c7734f378fb262b1a759702a8becda518998f1a42b01cdd24ae0d8e22131115de97dd84b8e855017e383164f8dfc17ceeb60581b0338738fb42bc04b104e5d4411fca77f3fa26105206983d6fbbc1f32381a20a1f19cd1d5f253a08024bfb1173e20051b71a28d59539b8538969a18c2aa2000e7f5c3bffafe80723138943108cd765410e22b68219ad920176d30ebdc9fd0afba0deadeed66d9d9d3bf0f776cc6346096ac5c49081f15fbdc55f86f05de23de619e6f855270ee68a5e1297aaaea2a665bc42043f55f3c828908204a908d72d6c023ec60830ae8916e55934e649dd7adca0c2b58fe9a4c40a92cec180026f2f7e42e39897b917b0b03e97bb87f1e1d5946185ee9d764704040277c39b2f84392baeb0879907335ebf0482f37cfeb514ef87c01ad1f13b614ea826fd2f80f64933581aa2b5e6131191de120286bb50504635cca7a8f15269a4a2373829a199fd329fcc878889021c40487e16f0369241c0cbb2ae0f945958606a012e3a1b66c8a6b7f7b65e30330722c64694d099aed7fc8083452bffe02065147766ddda24a2b87fc63c711faf1610a856e0dc598adf4b21278d415389e1a447b25985c033174751520935e4aa2b95cf937f9bc27dc22647d6bc45a41dec2f8c590da8196130ac993559939b0a5eaaa64a17cb8ce86ee917707085e1b86966328768c56adc7bf6888021067f1819da51f8fa6dccdf9140a8dbc3415a17c4ad39a51098a4c34de54d6e129a6594089000238fc00fa438054b303e7513d1101c4517835a403297f40f4ef31d1307147f0079b03f37594c863405bc5659d7ccb0891f7e5b001204ad1eb6f498d6e3f024b0864c32ea94a089378d2cfc89baf152d85158a6dd3e46e685a828dd0349c7c08ed6024a3a6ad1c35e711ef47d2f44eda7819d8027d7a0bca8b2fa1d0984b702e1468ce807aa119937cf475416d709d0ae04121e993ef42eabddb20f85464bd300980602e9d6d63b387a6b784e78a508674e414de5b71f048780d1f66bde68ad920ed298c5fc8a1868588f8ab859029bbc1253fc0840457a2129604fc5f0b614e5cb2b4543e426488371136b6a5230d15396ebf819754d3b0c4ec3f115299de5e6eb9a1ce12880242d91dfc3bd4ec77d40e0760fe429e119b802a8df474873e243b2d7379ac1bbc33c51b8d7a128230701ba8a18d9bda2a3808ceab5d9b27ae4b791e7e263dee28f18979f9d845a303b152ca40617425a9631354406d2849e08bda2966aa8d064394d1b1c54bcaf6f07a9ba0210c4729db5b061f523a473bf3dcd65417d6de456664d2490344288ea6f15141639d1daa3cba20ed64c4fa4c05601251c45a596ca184906f35780c184c0b826a29ccec0e475f197c0b3268f1947bcbca3048aa09e0e26ef740444eaa6e2459404eb2564a789100b61c386b0a868c304b486807c5ec7307a58caaaca25c7ac717809575c69c4748a25e33b3f2c94f77e5588b16049872a115832bf958c91da89e2ad04b63633ea8d4120032949695724504277a7c13294d0540a406077413709841b75a0ae837c96c95cbebf6e23ee7d56299479bfccb21eb09459df8d03e289cc6f37cc181c9d29cae6b974a853cb40e64cb927c29afafd1516ca4d801dc5ed5a4c241000d27e000109347895ed0465d9ac48c9399a04e06ce6cdc5b159d077da5a542f5a3f4d7bd06466626ae456c33f3445a2e4b165828af2a28e1173b5c015ec95f121f41501912d80557b1881fa3bb10e30039b90bb2e454e3dd3fe3f0432bc5c6197ae2765011c717ed951d8090bd5aa3ad11fe03e1b39d858ab26b734ea6621a2e095a2e5aab2a2c874444450bc065738c019820d4849f36b0b181be4afb2fca44161fa666b821f4e98b892d25da8e97ad206928c323d242a776752c33e147f108848686204f221103ae880cb9f6700709b4cf0107dbd6db3b70a89e9044d201ea79191b82f1208000ef44623f492ba84cbe9656c15f947b9cdffc8214bee3c5328a4040255b720f0866ee6ed7df8aa8ed1624a9a29963a2b49a89cc9ce6889e34b44e5cd280f1f022b565d3ee933c15b9ad0842046d63065d1b3a453b4b1c8a34f113301eb56549d181c12489448028d037dd1f254cd2f8580a42520502d82d708323bb66002e2c2b23ed78561a9d657bedd1c54b727c026d48866c6664dfd1bf6c25100dd3d79516aae134791849432aaee999a66683ec4d9e4bd55a0a5d21bcd6cad325ae4ad89320ac06534b67531e86f3470f8b90e82c09a9948520902c1c16bac00d882ab465f895b69be522e4feab6d3dbac0c74d487df9b80d73860992f021bc8a3cb9b2f2e5782ffcf4e6d89d5e4d7ab6e03ab5189384598f1c2eb02aa57c7e7158512d8093e93ea635efc420e66e7d4c8bc59a65302e7a12aaa30e0fe2004af9bd74fde35257799cd83b36e6372c64950f84bdfcbecf3fa4520740eba527e8545a58d34e03f1813c11b4ccadd06d76513f38452d660f8264541097ea9125aa7954a4d48369217c97f09a4784a2507361104e6232fa9857a8fbe507fa3b5b14f18108b988600fb016c10d23fab4034ea034cd61781121d4434a3e181b1ed19cb0ad6b6c989550b98d4640f85f28442cb98998505970b633c2412ee8a8fe9acb3fcd78cb20600ec0043529c24d023aced2ad377fe8cb7faa5cc677c565579b2a5b5262a84c24e12506df1876cbc89d60e25b04c049e52139634a3004a5ac8583026b4542b938f0842e0a322f734ccab34a15a32c354aa44969a4c233e4be948e6e27e92b4f251f01e08e0e0c95ee0e07156f06a30d2d129c4dc4c5dd870df2eba43c1fbc256967a9487b67cff2a213c21b38789836fc9a410374be991f55008adfbd81184854a44dd4fe62d4ea8fd9819a3ca82a852acac54f8edd946017dc8c9b2df34bb5ebc10384242b2f10a55771c7df63876a96e9655374ed7bc0e95740fb07ea76136a31e099980a8fe249059e375fde260c3e85613e1f0bd75cc518b89513d4bf50277b4f54b91da47474bfd682080d349b0da4858ef3e0c140e66cdfb2f0e8a889abba29119ab765f6f23c160a23f3361415438437c9d3a949a45ba4c1059a6eed8b6f66f028b7bddf60f81e216ac91d25c2d97c86042f398025ab298d8b787cff9b16db4311252e5c97e17968180dc5c09443eba4f2929eaf71f3e0d1fccc0c12e108ba2b7f65e6fab2539b12f641e423b5653804bbcdc47f896a728529b33166318e1fc1258fae34320cb4ee20f9873a5e57e6bb536b90256de23a0aa96bd52256c1f2e6a62110f63b24aabee2ff8e13f549f7ee4f73e8b25cd19bbeff64d303bcee4df4bd1569d5761627a6c5ed799e9276d46a85c817b1fc1596e95bed6fcbe3519ddcf1f02e575c20a1a2ddca346aad99d265684945847626da36b5e52c97dfa42ba544736ae66612612689a1f2786db92bfdf7fb835616be3a69637366c832176918f42483242f348dfb692c88b7130141dc829eb4c34afb963398629ac3fdeb961fef78bc09761fea59382751dd1531599247d1b0828d88f03ceb394f52ebeddc46962a349c6383e7bc7827af153fe7d8b19fde51f9f07cb53775b8718df4dbbad63ef0d2d64602266656d699b49ea4a18f162aaaa760c5f4554c4195ae7fe2210b2767d74508c26c52e874688283197d83e653e2ae18bd5731661978aefdb7ec135a3ba8588e15d8c462cce8b71f12f0bff0781607a984f44f0cbd14a0791dc17e094715601dd36e1e38a705f9a865c5eb712be36923eeacede9936fbcbcac0d57f1108836425f491c47cf9d64b74b14c44f52c98b07f339fbeb926c663a916c6a4c15b0a1f79e64fad2ee6b67c377f2861fda7b7128f42b10f75d95f21d7a4087f5cda7eb9d628a1fab860de9ab270888eec290890109f6193b55df6fe431f588a9bbe38989340f1cc4dace342d1acb035622e18722224bb5facd555c90f12e898486063babcf5b9626f9b3d202b7e665dfe4171bcd7d57ef575b5dcb1f9acce0a96ab3d737f1bc913fe3131ca9b6cced1e2d3055a9579f9ae22de6e9af72f81b863df0496565848c5690a4d5323864af520a95230bc61bae3625aef4b09ad51234da9f69581437e4bc854fc3699bcbfaa74bf4c740803eb4e7269d2b3d53282ac101e26d2948d339c495399309ecc38f21e9e6357c2559c6dc5f4ce1f6fdcb8f59740406a71071057f513b024ed8740485cce0c1dc2b6dde2ae9f898388375321bab4a3cd86562afc042e4dfd45e38b4adcfca5852cc412f60f41505e8d70afefa1e5d24da73a082fcfc7badb320781de6739d45e9a14264b6d652740fedb36c8fae69408942c836b2b729089f9ac5202a968098f92c012a893b59b03362fb7c9ccb0b551d48e00ff0e655087fcce8b06dafcfa8ec1eafa578ed46321fa1e327b6ba5afb6f73278033b8df8176cdb401cdd3c4de9eed805ea196c406848c1765820535699fa9497f9246faafd8740d3199a4607442c796e2921b90465d4135ac758795e7dfed22a19339eb04c99b64542ae862173f152e1e1ea2afb62193c5df9fe8b403a89cdc12e4a21f365ee6d9a0647a8a5046a6102bc3c40a0812281c0ea5de11271c3c733971e3667bad451f210f8ceefe38b40f81d26aa5b26c9a4650b7e592167ac7eb18a56f525fb8f569a83c225acc6560ce203dcd3caefa6585c74e1796dab6f43c30ea2bf14f06596cb1715037fc694e3b51e13dd62b15c84a004a1d44110b8decc729de1f48e997f66b0e542996537ad8d698b273b0559fbe82015eeac8c8a624363c0f6a03cfbe45eac81dc16038c57bb6d405609c9094c25b81371acfcd496beaf53ef8533df04be5e3fa64ee9838f986888a54d9452c7826ea05bbc56257053230302dbd3b9109c6f6b0a596c881244ca827f6a09956653e9a83dd8659108ccd9f2210541489f186cc8b969533c615842cc6efb66d16763e3aa552447a85d33ed50c13d14e7e261db441f1a581967bfddd36f02225613cf75f636b8ac49c9d109f025b027881874de2295cce3de6ddfd936f4814d60b97a7a6de8e9622d5b3238b0549918aceed141fa94eaac32f10ba62ea93ad0e1b6ac52c312fb414a58d09381d63633a2207a6d3592923e4596dbf376b933890d282245c38ac09fb1f6178178959be6ad73a3540e5e625aa66dc20d7cbb494ccb11e574633e630c8456debbb26c8bc76ae2533be629b5475171acb45dbbfd2190b1ba340c9096221394c51ce123876dc1bec3d28ff0accb3c33f82c6256298f1dba6c7f2ebb7daf8aa51390062b63bbbf22a45f0935f77c0dd62f296d9779a8dc31b9374d0fb817fd3c197980b3de75c19d4b28a0105aaa90bfcc69ac0062c1df74784200eef41781253b3b845b79de5a417da7294df283190b50655860c0ee7985537ec5e421cb6272dfd89655b7f7e1cad10b98452464fafc0f08f5c53ef645c1a6acbd9dbcf61c376ca83c180510f3aed735cf1a50904068e11d4238dd389c7088322df07a5acd2b6734fb5b9efbb1efee4593777f1398d11a4a0f4bc1f28a74bc38fe44cd68d51800a57eb3eaa0ba5a6a482450d3ca902e98ecda8d53c8022e902282c874acdecdbfd947092b3ca8585c989d04494c5e2c12f91584ca29160495e22be615f625b86ef7ce1585f49b155ad960352c1158edf033ece4824dfc2610da0095930c842d8d11a46e4356a5bc44d6c09dd7dddcd74c0e21647a6bf2b0ad347c1389060787c957275b5d44d5abc5be9b7fc9e84b2623022b24dede93f46911299cb0602ca2b1b8400823484dba48d82a737790501796e00a66c5f1064192090c125bdb68f9f266ca974dcd60c517818c8e32cd9655b97459e0760e954e620050672f7637bb79cc11111e333d61a571a27a57481701961b97bb72535faab1a64ffc3781ccdc06d1b2b6d32ea6ba2872b7b3316d867c74d783b329a4d7bc0fa31f02086c3d08b415fd0aaeaed4524a6b5c974b05a06c97635976c3c643ff2da220b060b20f4e331711e5cd6863ea890576ea98dbee4a7a18d8de48b456d5716c011f120c7cc878efd6ed52d0828816c359ffdbc8344d7e02861d90502fe1092e67f43bede60c09cf3c093cc48e82bc29988ab5c270f76edc47b88ac2d0b811fbd186c3c2b5d230d3482e0157e0fe2490b143a16a654b2b052fe8812f335541c412ec66b23070d2ecb6b6d2d1619e7203cc7000c0b2e372387b7b499f64793e86bff2309183797fd0785cc12d17ad6e63a76bdbf7030aee333a09e51e9b09e61b70b732459985dbb5e332b47dc0857fea6aac3e721ca54938bbda199516bf1c64b3b6b4b31a589752da00c6a528b4792e63a89983c0ad8388424d70e1b9adeab28cad13ec4aeee0248765eeec305a41a375360ec5fb1f001be168af244c6d60480066f4f3e4fb11542eae01623bb614285db729e149f6a5cbbbb31d3d24354d3d3d14e695ed4dac34ca8c0f117f357e089426c34a0d8715026b82b9cd961a3540bd94c02b64d0c16d1e0be66c4b26a19319be691b967deecd3d749a78c886ddfced08291c6115decc83bb2f69210764bbc3d94309fb1c3e626690c436c315d159d9ee80a8105d7b86e586bbefbafc55ff5248b0f6e9fadcef2a2f8bf1491b4a30e74c539c849d502e69b08230f69cfa126f2e990c103854d2a3b1186660619852573fd031f08d5d9623808dbd58b7773e1cf6f557244afa26460ab031fe3c2e69a0b4fb1ec61194f8a286ad89d9426ae0c919b46387f1efb2de8395018614f7f799ccd2ec53fba026f115b7efc3fd49fc4a9ddebca53066a5dd50bae12e9f898c327e624ac6adc76203efe6e6a487fa490d1246c21892c0d18c872f34261cd6b6fe2363d910931fab5cfebcf961965c4be32edf4fa3c3adaf115f44f984079c8702d062f03040d00be8f83edea1bd5be90a791a59250f503ef60070122f4f15ded8da91b3bd895ec1e5563ad0de7580f464d26941a393e56fe61a1d3b18aec50812c81e0d7b9909a2063e1cb71de741e324f8cc1f2ba3031f66b86699f48397d7eb96c2dc89fbe942457873c46c28c5d8315f1ada7e58369f1bbfc0d60eed209d2629fc62bdd79d4f270c102090fa44992e63a79312e8b47bc2656cd727dbfb0bc08b954c2daf00011feb7efaebdabd61f1d2320a8ed75fbb0d20db80c0bdf3f362b5ec385efe3b0f437e03905f9288a013dc6fca60ad0d72e31500312b2f0aa8d96c7a5c3b41286d1ffce12d904cf08827060bae71fce61551ca8d2765cfa41f610258f8703056162cfb4f5a0e5c388140306c47280b276d125aff840d801604932342c52bce545a05bbfb0b6122099cce00e358470287fc1de7a2344b58483e7ed374f52650ac551403cdebcbd2b27279a88b602aadadeec977a65f20fcfdb9dfb032882902fb21b32a8f2120c1c7c6204b43233615e1f668ea3e75a1307b9fd5467ad0ac0294ba639f6da175684d54e1856367b2ea1ce0ea39f89366a368911004987d5a8f3e5cb8d448e052a5b846ca29765809563499cb94f5351f08c6ebca64e73a7526ec023d350a5c8fcb57e11a9d21c4d996aef7cbbaf8e5b601eee79d57b9f82870b0dd1146ee5524103e75dd7bd73d73131a9a5536afa58a665c5b08812d24125e5100b5a64fd8a00af26e7080791397725984eedbda92c003048ae11002e7c9bce39c2f3382bc7e1140da18fc61656cb79cc881605f4b37427a8f44207eef4d3bed5d653c546aa5782efb7def63b85951acda4ab358d4413fcd3e4fad99ee38602414c92419250773e93004d2a1885268a66373b591caa810d88ec4f11e777dda02d0ac725008748037dddb4ed3be85b05e4391088ce94ee864d6dd72d5fa2766e43710583306f3f735f6d325d2794824386fbd81df004c6b3d74758122fa802fc3e96f78fa97096d2209467c18b40cfdd6a66626146129b2bc4a33ad6f766e4be9d9d84ee22570fae0f450ab337660728610d89fe3858844a3faec995aeb61dacf975db77df641fc24a13d42abb66eb4a4e346585f90b5a56caec4e9db7ac3a4b96303ef83a7c8325748122f56b4a7f986ca8cc37840523dbc051ea1ef7a767b99b38f532b04d970fe292bd3b4786ffbca48a028a1ceeb01d0d5d2886eb5014d08bcc652fa3463477d37c0868c1be49093b2b9ce54d0a5e403eefdd9b8759b48e036310d48c6002bc818728b4bd4e03506419b84b1f862e82b42178eb7ecb15a26327a3be341fed93a08e8b44fb7831dbd37ba893378080698910864b5af2fd2ac757de2a3da46904c5e69d7b5e0122361ba265a78e516786381e3ad62a35309d66cfb391e10dd09365390da2b0e7d6dd375d6ad0c000496824a29944f321168cee1b8ae4de29ef9520d3c525165f18c50620e5bb2689288f1c60ef3ba9cf080c7badde3e85b441270f313c09a97b1f4d37d71d0f5556a8b82035fb7ae91e1acbc682b5d12c086b53235312502d7e3b06cc25202ab1d560136e490645707af52280759013b0e1008410581f064d79849c19b76d086454c0bc703a87e9bfe51b442c699e20673af79d25227ff8665696f84b8d6000a6cd308103af6f6f43da209082909accfbeb7cd133f4b87d72b59f46deb6b2350add08e7b09865d9eb7b112c1c96ee043085c473e2502615e96cef5810f57d646ad68dd9885aceb70eb004f46b889f9aea4ac82f0dcb252bb5e6b2af7498c20f44a30cb6e8f6ab9846696e21943cda335b88df3608a701d17c20c6bc33eb8be3fa181e3d885c1d5993fc39980a0105872380b7ff2119f065cb7440235526ca47a24c31291c0c6eeb89d5ddae80082971152f12cea60bd5a0d1483735ca12b39237c0d1e044d5691026cc3381fca340168c7b15e91a18433f81251c27449742ff13c9ee58d83c105aacdfa95fde8c0d8a7f547707013a31f07dc618be8b03dcf326596cbf60421da2002838040b38c03929051ed9a62bf2bc0496c1b117f795c3b24fb552b1d7501e22a6b4c07fe797c442a1fd54038bc52574858730f2486655288cabcf443342d9a07642a7e5577c1b505f87271810c94140cd88710c3743b181b8aaaf3f8ae0781087a5b44baf7342e1bd47100bb724e873ced67e02093db39a2f026bb716343a989dfbc64a5462b8f3984ae73d1c8b06ce0e183e8fe5943e19e0e032fb40e9d644e56386819ca423006ed076b266b0eeae07d934c60998a5fc8708020af29d6c3b4a4822f968906659bbcd421446289c07dd5e3fd175798300e00a0fd30f87b07db76c48bf772df77f0ac82de67e78b04861beae0bbeca7e32e8a059fef334ddd67b5ce14680b50a923e29dce9fe5c64028ac941d00a732f8e10b12d82db016442c259b4028dad602bb412a5be1ce329012204340c203c043da086212973626aae2bcc3f830eb22f45f9776ca8332dbee402267d52dd3b4790b7159063f2ea71921a3d30df6f47e324d0b6c2a952c2110309ab9f71b60d8563bb37595df9483950e4811b36665d5f667aca291df2314a6af4b1951e3f4e2344dc7d0dd503460279f49740e287f7bc8ec3d58d8d25942041031e6b0a97402e3b1a5d0472c64c261f3dedf52fd136bca440fb3dafbd4dbe558861086e38034383720881ff10346118829866520070b84f9a163834d8c286c602f375ce65e994309d45d1665668a94fb03423f5b2dc1681af63a26043cec65c57f6ce063677c37dcf80faa2e6c667961de16da55cbaa2c2cc5229994ac182ef98d0ca90af784404531cc45f410e1e4fb58350345fb309af33a966594fae0c27212627d7f8c619a7cb811f88276505a15ed1dbac5a5da406d7b32ca78d857bb924013098466c5e426236326ebb5afe655d38dc1a783159283ca7039f33ef8b632864b798a8c9d71305fb8b5ad832c2324a733c0556a30663905b61d77b83539a62d21ab309448663fef2be576211bf8a8e35e2668e0be40d36066e6a5332db46f5c9661806cdefe5ef605de1ef26270fdbe5dce874023564ff2d3edac04aee2e80b06828a991bb142e09fc9d8f7031d0281f359726c1841e57120302bcafa99f6927a18de12ef898f5b9741d8c1c92f6637dd29a5f563c3cdd70ca034f5ac4704a242205d86788649e47f58e6a170f7000959f6dd5bd3fb018e61bfc7091806844dfb7043396064ecb28e60621c3b8288c24d341cbea959d7981f1d0481083b14aad0ae383669ab0ed2d11fcc9fc9b20bae76c8eb342f1f9701a5ba78939b7edc674d666ab26842d4244c3bf630f0879223db24d4c5e75f42e093fd3c26de4c00ee656a01e8c1ad7bec2cdcfb0d9fb0f8015a791f30a460219eb5dcf494701b5ae7112b4a02356a606a7a0381a31098012ac69e6c29ccc3f1db381608b0bdcd21abaa522642ebfafd4ed9c8d80d29890d2d8e17d6ba00531add3948190775ee60bc274ddb313faa28256925506cec2c2d31241184d98c9e96ed3de318f4e107d89985fe81b01b68d49b5ee0b7cf1f02fb38a1c0305b9ccda822eab28c65dd5807e5f8c3292d4fec7898a69057b7cfb55be2d5fc36323cbc9405412dc715c3a2154bce6c8ec31a8b0b4398a273786209522c223a6b9bc1a6854e5cfee83d575d20f8836f389630ec1ee4c16e8613e6132c84880e674f28b7383f66a9fb599ae362ab28de1661e4bd8a8832d1db7ed691685d5e52708d8533c3d3eeac49f3375190df4f850f28a78e41b5852805bf2b15d7b50e632a411f618c38658e689adf5eaa831457ed3498a75d78380c23c33e28e20d8964080fde2d880939f5e3e5a7bd03a839f6d60f1f0243a5864420f3cafcf321e11247c9b547582b51b2e98389513cb3cd40df7e7eca003ab4de9445268d061c31389da90a76f8bc0ac0086891300384dd43ccdc22f4f1cc4d08615140695549e01149e68d38e0a49761da8671bf0938cf61ec3d5cec720cf7ba8c70138824c20037710707e7b14f5d18d28c78ed4e9d2c82e920629f3bbb4c4432450b2ce66cc4d3dc0d15bb94e9e8c13f563e5e69a510bd05dcca392e37fbfdc05880068a55a5f6d9826994d1833e7a9104c52ce89401d3fa4ba05ad183e094f1256c2ba3cf71b8173841d034c2880c37e2a411ce013fdf97613feeb1c737fbe41dedd07efe10a8c3a4efba93cf6dad763a15b43ece96697b5c216d151a4dd476b9fc331caa75d9c2795a4bf61e339b794ab7313ea63c7d57e54577473944e833a95181c24f70f611927ddacf6067390b424742ef49573881105015c0999be4dcc7ed41ab1fc791723b4cc3d08fb0b8b3071a87dd3dfb210d3c946d5fc4ce6ac46cdb3559b74611ed2cfeaae2fa8157111be9a5a1f29e43f14eabcb2467d1de6409ee3924d754e6dc450ae18d2a56bfbcc38f16044482c856e930a3f4c18e0a104d06460dce113c8d8c4414ea26e025c68550257494cd7b0830337edae10c07e8e438de84dccbb201a4493fcd39e89e869772501b39d94c74b1c49038280bc0ca587992d94e5748435d15daecdd3c6537d6002f2663691ae0b077e2e869c2953ace29d0704cc039d6efecd495eb167f871b3288f149299984b643509ac945c2031088f73c961b3c23be1dc7fe0c3d1cecbd403f27fa10c48660265471c1cbe6d00d69594acd7e3c99c82f160ecb0ec66b6da2706757d436ca2895904dcc9576de97f5e3f934a06a27300c80705c564950d3df4d2c0fe55a92857bf01d70b7704f5c1e5d127035e0daf19d72e2132e7f4efc29648ee668a2a3879482446a5a5820903bde0d0c45044837088b3add9d9ff025a01b7d5d3716717235ef5aed797c1bdeac2bd8d8d25c74676f111765b5f679bf5861926244aa2746032a713d7cc1d059e76c7b837787a0e7f56aebc61d5714bf0b680aa0668bb9dd4b13d97e7c04343a7b068ee77245230319dd613c007b103a803ad8109849d813ba09caa6240ce118f7d3cf1b9e2b98420994e6835c0c23c5d501c71c87c3158988ca00107cbd36f4c8c28f67a22ca662b439baeb0a699d30f0b7f7e87ad627350381b089e39ba9a38597bccd9f2610e91484afbf3e4e3ef6814ebdee7e39c8389895410882d79b101ced84a3c33d2fe3718c70c630a3e3002e7bf6662024e32e2b6035196392a564ad8ea236626306eb679d3e13a392e5ae37b1e993ed8967f560326d5aad0d8c979751718b2bbdae163ac7989059a582864b7b59566d30fba43737cd31ad90b86bfb3532f807324ab7c92c249802774e1b4ae7befb1e6a488af91d60f6b2d008215ebcc673877399861d6fb7b4be7a732555fdce7a17e71899823c420f0f3b095493144c663b4610ba96d2b5f68fb59ba5e366a563e9014b6f86a687b5ecf98729d9619dcb4e122deae562e24f4d68523adc1d36354520fa7077393d5316937a42c8e74eede2c323b4856f80f15c20b4f821410e331cd7720eb855883b98563843050701535f175666a46505c6b58e81bd7c91831cfe280c074585d9efd254691f67ea76ebf6d8b8098c4bab372f4531e082a63bb0d5f9dcb8584abb0263b66c4e7045edc90130f351c144e0b67a2b852f9686443c373534cced12950dde8362c40ea48f751d503805be1302626a1a02df77d98f467a28b4dddf40392798b934e2cac90ae72ad059e8d2c4a604f28adb2bd4396464b7f0e5e8dc2ed0043162619d457488b70e4a5532fec99ac4029160174977a75f6c0f81dbe48ac0540508a334ca83d5782252683adc05a25ddcc745fc246349c80294f020aee10d7285ecdc7a0181555a0542387f10d41e713b65d59eadeb4cce32a7f65fd625b77435cfaab4c2e39648b87a8d1602bec2be67a9665b17ccd06c73944d717d6918678b244165afebf6d3c78eaab5a199ba01a316899199449cc4c4105ac3bf13826efbb8b02c831faeecb3e4edf1a78cafde0b246564e7aff6bd693498801ab5228aa80c7a3aae8629d4f941616df67ebc7be5d973b049323a9c2b4dd4688a8c8b868b0af1d114c9d1bedc6854b6e8d5b7a72172d738e39b40e9061d8ac60ea9ad77a346d231486a908e028e7f9610031e6492fdaf873f17ca04dce2c6568146c781aa36d34e7aa6ed69f2d638c34b0265f14ceb8ad85adec89cc0eb495ac7b42dfee03ee2ca0663213c70bf0b3ee2d27821961984ae48a4d0ab29435cf81ec68fa37f3231644851cbda2645b034aa07b471581002eeb095d26e4fa73749400c22878e55ee9598878d9771fb820c496aacc4fc9c28c614b1a86c1631c614313fdad44f59bb29bb43adbec4e66225f7d3dd7acbe72bfa85f9cb323ee5b194e6dd2425b17aaf5df4b1f219b5110a7396dcfd33cfc9c7c0a7ecf3be2de186dd9e48d3440430515408c26846f134cae831b96807756b13eb2947cc6d25020bd900156ce5acd8a1b89a298e0b966ebf54c6a2a4b15d758127d4f4d803c8b607627e889c0ea996c95cd57c400977ad911d91c18946e9effb2610812fef6618491d33b1342efcf290fe04c1324c0880af878bed408daea57ad56e15ac2ff223502d93a53008906c5c4b21c9dc88d26a230825e61352382e8584e38888321aca0f6c8975ce09503cc16b123884fd8ac5eb359638559ee78e4157840773cadf03be78717d4496701182c7696ed9c521290168e1a1044a30619b549e3fa22356028bcae890a0719dfddac2a64daefe41c6eac7672ed488f4ae917be9be47998b64c353ed5b9a79a0bcdefd2db9a86dfe387c09942e9f33779c3272f15e1e94516e85616c26d1142dcb44647e06c9be6e6021fbf86237a8d1a6e86a3904de13c5c7e24baee3d6c69eed334fa5755b68bf661f1496504024c24b51f9a14a7989c448282fc2cfbf2e86e453bc37ea4583571d7cd454594fd450edf3c78d0acb69b9bd976423c8125115296635a70f7a2f76c0d3ea1d5707ca365d9984627d4e9259319aa87219470707e1f153124e779d49ee5d53265abe8bdd115fe6f0cbba68065029140162c949f3863bfde8e889c7e6eb31314f686133d184a4bf4a3bf0962765ac8a1e87761ecabd0681224a2c82c8a62e9de68b3e800317d442de7512989b5015b27b469746a6dd55624cbb54d28b3585eb0f8bb926ccf2a013b1f79bfa8bdd2f31809a112c015122049abe08dc94fff8bacdc42e3efd3f0ad8b781d880c9609aab7425f8491fe234c5b1e8ce04e24b3605494a0cc07fda546b7605db865da2ba57b6cd3e04223294f519ebfab8eda827da021fada1d68736d5aef88de25626c1f021cb25f8649940202cff27a248f41c6b284619544ae85c6fe346307388f5dca4714dbb17604583a639f05257cb08119771646934bfbac97ea9ee681382ad4bdd28d0399b3db95d86be3e360c6cd10f4b83c41ce5f0f9d1163927cd11ca69aad08c18709811eaccc3784de30e33baf43ec975126911c6b122fc780af88f9d41fcc700629f5454639d8d6e422fe95aedfb8560a26ade990e3fc9ea9e96b6888957f5830825b8034abdbd161f94832c084a489418f7747ea42b4c85be5fd59422fc0eece80300f30e7781580f4012f4b66eda9ecc8580569a27694c4f9f216da4d45b7c7b8f070864b66d9fa2f19792868fe64e1ae1ca7ef6b9d49aa3477c71ed87b4022892e14e45d3ebe2e3a2d1d31e94c057468bb42564105571febac9e2ee752ee5381e3b0f4e6e0b0370f67b40f596f5beb769b97b7fda25be91e0d0d44732756c6cd9b4b0ada644de6e1ab9e641c2ad384b48ec74b7fe8a568d89fbd21f006c45f6544d38b9a6a51025b0e7fe7dee6632b6a8eba2d0ea983e5917ec8a501e1fb8a27e624b6909a9aa6c42a8b08f6ab2ac08030e36cd05f65f214058a69d852b2ee5db9e5c762a5704a6ac92cd999f1a3ecb1b935665c42b09264248335e2a01572869eaa7c94111e3008e5490584a3fe2ae7b09ebca824bc1b919b233b17542f7b1dbfd4875d9d880141da0b0608bf2b46a558c7e1c810e1cd4ce22fb04b3020115ebc2e8eeeeaaaa9714af325f5b9e2467b8d00f8aed4fe04fb57e19e871787b274d2dae8cd50c1b6fe45dda86add4d3d672736d93d676714c553259ca41ae15cb11be5699a326b60ab92504c9cbb2dd2791c2593be4d607c8a678360df3f3d7f0cd611c17e687fc00ac762320877fd8d889c0a452d70d0264e747d079f9b819dba5f270cd9f788bbfdfd9c52559e4236688c1c69ef871956600234b2ca73912f86439dfc5c87c6de4a0e501231c1f90e533bd0ce2a98c9688fafa35022e75f3574c4c3c2073534023b77df6ae470c7e33d1e725d9ee11a14f1bfe9f16a6a219e04d4989e3fcdc0cc0a2566fd6cae8ba3dfd50d3b03c5640bb677131ceec44efa07161ced08155ad8e431b198593a8c9dcab5a5186f421785756694f9936c36a2ab4ac8a221ceaf198815f70d103e2b014156cd1d793c6eb9a3c2bf513421c84e27718a9808b1ff7c1ef14c27d612bc596f0f496c2c6d04d29ba20beba520046920669e8d812d820d25f8c232e25946079b7eee0461c09e42931bd6e03e56112f771c4706998204dce24025d554661aef38ac7729cbb0c270259f4ad6e7f38611825632d03b722a86cc4ef2adb8353b80d3babccf7083bbadcb0a4a314fa181ecf0269d7c7f7cc321b2238465dccb646b4c08ccd760d8322e7d484cfb44905d3459bc7c670a85b9f087cb3c169b4b52e926feccd7665e8e0cdd1c363efec19b75348b957faf7b838d11485bb2105f0afee94eae3184ed78625762c1d72a7af79095559055684e6456ccbb5c07efb615dfc3d490e82194e7ac4142a45e66f4717a2b19a354adeb4eb84742e431ae25507c2d8a3f2e1a42e5e0ce7614f28a29c016f10eb8290beaa7593b05d046c9b495dd70d5de4e25ac26e9dcb29c35958d087e7847d5ebaeed6e427836936beeff0c2cc172a79a66c2ab804da17964ff49f650c40673b2028d34877a273d2044c6a4cf7ed129b2b930d8dce02412500fb07f9d27b10f6b42da3257a4121703f5ac96db39403603038f6b7b0ff551a6239732c2ed6e5712dc0c9f53f727252c195803c81aaf3a04f1c9dd612d839e1da3b06a8d3d05625eba2302c9e930d700ab807a473ec21e0fbbd4aeee190468a45097c8207c8216434062657eaf78aa1f5312e4ffe7813232abbf37a26c3afb34e1c746f695b129f8cf06a749994678b82044e62401057d745abeb184f5d68df30d161c6debac002cd2dc54ab1cfe0e1b18dc68cbce23bd80c00c1da30f81102c93146d6496edfdfdb70defbbdc332ae4025731c87880900d5b4434aed4ffca5e2a9139f74bdc3123351ca514270079dc11b6e92708a04f2725b4d26f0cd0f6f85440ebe703d97e4081c1c3d0fddaa5c24b00618f5ee1c7a40f1e02c6f8d2461a6fd90a66dcf130764bd29179f8947588e895d032cd3fa10baae0f5d80af60c261dae53e5e1f0154f0c99a60db1f1a094594741d7bac73acc33d5f294da78db4ac914a5d8e1d2412e092c057938d1a530a00d9a611c6925b9a8540693baab8c1ece45edb53ea48b2e06e1c4cb83bd705630fb9af78f53d8ec3c210a667ab2cd711171d0b5b8816d67b9f995c421800570fb43d86b60f2793f0446bb43293d4e3678d3dc4b1038af69229504046c2162d97e2cb7148b5fd040d6885a5b1bb95315512c80ef8da72dee27832cfd734f4b220d6ecd2ea4f9354cbde0b67db9eab8ff4fc2f0860f01dcca9656c26e5580f369f009beb98bd98fde558c3b00f415b3f581062a512d4308ca03bbc0749c17b29b40ba5db7c3da01d7ee50ca27a318105f3384eb11ebc7a565ab6f9e9d1174514502543796a6476cbcd8157cae9c81734884b45a886a89205c591ad5e598bb0c2b65d9f0abe65b73b0b616b5beba5cb6c5aa7d3c25f4ccc93654d5671b27619d9b1731fd0bab187f70bcb21ac64616f04f1f3240d588c5d77e979d184a2d8cd0b40a6f331648e29010e5e88845e843904d8315b10bb1b24f68cddcc0c26b8adcf2c4f34be456b9cea83b8f52184fe648590796ecb72451e4fbe332170034880a9f1ea4f0e763b486ea5e77905f6bca11488dea71b28461b3bb528b4efc3c0fe01dc3d49bb476f4d03b5a56407090cc7e9b5fb4b870d10e5756a640fc619b85512cca72efd6d96506a8cdb2f4820a5ef94a4574c29285e88e1523a65a497b267c6b51555a76b6b653f5ae8c1a3d023dc0fca0742127cca7d665920010720cb1e68358725783840c60f1089893f04ad136d8f547be608dab7944e95424e387a6672a39641025bce89c851364cc579bfa57446b4440c16af56965f0881c750c902dde7a6a92aa678f03cfb5e48ece90041615b34889aa4f7929395beb72d07158001e4c408891666589e0af13060341837cb348a97362456a2e9e6c78d7a08fdf3882676297e2584a90d25ec61a6f50e01a23dc5a852a65e331ec44050bab1d3c48723c58fe229753a489cbc1238c11834edd3e4b7a654d6577d302e223db923f09d591eeec8af9a22a7168ede3a481ea2569165b61d2d402eae07c768534600b37b42802b880cbe0296640c1a350193c2b4c4b46d4a03687c72e9901908dc06b60f6943e9c4d554b9a668d6e3da109d705e7b7b9af5af8b49b6c9bef4181d1e79b7069e53f8810e8acce386d8bc70e7f3e016448e56cb920eb88a9c2bbccdbd580b412136a1519b802dc1a8b69fa6c0c631a04d788d30b256008b01fc49810599ec745936dc99f326a85b2382d6d1b208aac1a6102ece8cc699d0797225d7041c9a4258691dd83072450225557c5c3e2e8b4248771ed359ba84043e55732616644839733dcff54bebf10b6234fc50966af220a9b245a4ca4d4a301e143f320656b2f50c18882fc791cd816cfe00a5bb406a29d40ab23e0e3627c5ae2089dfa50fe3509f43a7dc876b0be7c4913d56ed3baefb1d9f21d8f1ecc6f5ebaa35bd204389b102dbad87c31d591f29fe5490e3882babf406144209794445519775dd54273d05f7383645d847d3ef61d806365751d5966b6c477094634af00f3bac267470f7415a56615f10114abff7b14b03fd14a7aeb798c949498e39b63b8d6e90e07963234713579148cc77206092bcd4a63f90398bb9ff0c067376b8e2cceefc243757ad332402a597d556956d9d98d2b660e2a974905139868fe75742e578ddcb0ef562e3111876f6d039fc04dc649bb8748b53fdd83737d29defe2f8b64d08d4ecbf3c7402794e2306eb89887a69fdc5ce97c572412adbdf0ff51a7ab9a48b7e49fbde5815feac004144eff38e9d2d51c99f72583a41b2966da715cfb16548d87715bbd45f592b2744540577f3732a23f87604ab68f8a15c83effc1ebae1066397e1d807c16812ebd278529299bb58d86b79fa23755b08519f62beec9c3ce119118258cb9d7b0c0268f3a3ca5e0a5d34a9a0e9c69947813cebc55f6fbb9ee0f8f629dfc9df9734392a8171a381ac6b373c4921e38125dc81c485e4b6c05788c91d40a93f07e691062f491758f0a1e34c81275ad9e10e1806de3b9c829c48221a4ab72975b4e70a53b3458ce7b7d641fe7c058735e8de1569759140ea50bba4969fdd399200bafaf259ecc919c0ddd84d8a7a472a5debc2ce79fe1098653c19b8e67ec502b833679f330f41631295a7e8412a833dd995030c2d6d63eca186b9f461bfa5cf71009f6e4f910581527866316fd269882db651a47cff5343e25fecccbdee2a33d65fa3ecda7a57712397e45baf4f665d9343f7f7ee7e10c8416dde8a6b4d89c7947594c1102ea3e0f1759995051d4cc4d8ec5570d35c663239a9e19d01ab797a438ae70d8fde139f051f4e36b74c03a7190669488258b23797906797c61da99e6c9ad4f996a02bf9c4f9ac46ee8b415c1d48e04bb6ab69c26e9544f29c4a58d185dad7439e0c353abbc870e2353f1d561255c6636a794036bb8472dd37ce26f3b2e682d64a8e579113429aaa0761f0155440a6e3612ef789e181747612c08c086c073a865ba2a2653fd48a6a9f6bb2f39fb262ac7c4375fae2bc4fe60d6c9f08b45a06d092559a848de5ed2b3c7b4be3060713b41f204d7f7d2a260ad570994b9fd79580ed26b69df00c9152fb149bc2e6257748008f0662b09d4e0fe01a0e7cba01a54191903832e8837f9f84bc499c3399b8455d7a5a85be0a1c6c1a656e5d1efd1a0974d3d3f2f55d279560f02e3e1dc8526a29dd1e0b01a9ee1fc98c48c6ec876c26ade0222a214ff688d7857695c8a9d7055dc53d9eceb32975513679dfd3bc486f204592f2c9be6aa2512696241d3ca98390f4b456e775be8e053646b8f073aeb0f1d12e8354989bf6989fe2eaf61458595ada989d48221a4f9b3daf98aaf82454d71f02b959835b0a4e194ed70e665a1b2510413b0f7d29ba7b682d7369806af338ce13b5b1278ee1f0dbba1feb724f8030d21549cd14c95cb567f6e98e4932b44997efb10e0e012577b7722fa35bb4c59cc83915ceb708d1576d4d9db926377649bc7331fd3253fe192d89cd1122cd4ae0b13ae5993903eb676977435d6b1337bdc85966c09d775bb4e184fd1cd84606ed1afb81687a90164861a5b60bb0935b9ab0b747e9be8b6e972e0c3d5828aa443eb95eb86b7b3927120476c91aa5c4b96283993d35cf7ec4174f7ba4596cb74fbe3139145543257092d5ac2fe5a1d540376d838679656765d6bbd20183ddedb98050ced9309384800f381a5066671ee21ed4b58b4b38a41d2746486bead47a7cb014dad623f06c1552d869c836aa0be786cf8f3d92a69c1424b4f51781452b90db3d559b98d790e2e9d3e9647c51ab3979f1bc26890345bed5d8147220a8196c0e58bf2f6d98274e13095ac37fdd28f42d8c80998e60632ea5ef10ac3c1d91beede9b754d322b9fe817b31744fb29c4d03b87fcbe64ee8e0b17d9eff881ca06ad634cff950efb24724cf26f42b66afb6d4f312b7928a9ba80cf7acc443145ccf56999a5b3975aa0ce0861496fd606ce8b8d96598101c91aa8563ade7c9e2e6202d9ecc0db2ab5c5bafd6e89863117f5b53d3de25e30333c04b49f503818af2bbbeef1739a1eee58e3955c453abbb28f262be301a3716f5dcf057dd5fcd8e476a1d945e1d453265d87da64bd7804601d498e43cab5ab700658e78a618bd0c972f67b720f0934a0aa7a66e44bd522abb8579b30442b1ecbb690fa880c9d446a9f81a8fbdcfca42cd4b3c3e89e70bed3b0f5f7dd923f5e74483bfe93cfa59bf5faf0f0a7d753777146692974ac8efe99a8b4d085959b7d321e749eafe6e5811ed37d5a5b99c8bccb93bf90e867b95fad6c7be6a1d551cce81038b8b242a581ed36d76fa98625d96a1408424149d3b74ae2a857fb42fbd9017c2c974b86d1292f9c60652065ec7221db1111f0e711337c1ce690b622230c615bae317d1fec1632ce430ab57d9ca7c15c73f4ccadfd3e5d71670e36465c9dffb4a541d1d9eef9755fcf9211dd7a99f6b5320a36086d2abad4a9cb63f39ab5656c9f9a5b312291f5e4ec1028129f69963f317456fb7cf244064a199c4c3392d68b395e68bc03561d1aa5d2edc6aaf5b55e51c5549d9c93e1159842afb736be34febee058a22c11f9b56093c8733082edb94063107d7169b7327f1e5a08a9e412a89d7c203b60b914e0b80d6c276f5a2837d1f260802cf4bacf6847654c6592938d690379f4d63ea276e313b6cde5ad38ece67ae219ef99257c1593ff140588da6ed219ddfdbb4292892e5b102e2aace1a04f7dd88e09ebd92cce68295a070d2666a12a40f5cce72bafe269ddb34ead0cac81665cf4315ad89ec837c86415091ccc8c3568d67fe9270e9699466421e30e2e294d2cf1641ceb2ae9393a57a53aa9fa620654e603b37cb74761430e85d57caf192ab32440fb090e17a9edec90a92717ef2fd3ef4b034348692401818d06e291fc90b63bdd4335206e09920eb59415129389e8eb085f4450a5b9a50dcff6990dc3361439fe908e7260237cb0a2b69925538f2b3632f0f1b8f82a9fb2b62b5a7554aeb495cf590f354bc890b837175f4b356baa7f8aca12a2358e30633e9ba288c5bee5ec6bda54d95ba0a0a98173ad2221f0d3ca1fe85c9dd74408e4d51157c08954504669185b61be45609817e3fee80589b4728cfeb83bec48587fc8fd31d18e5f5b86efcc24ec924a5365b8d29f65800e5648dceb7f5087307099df18cd0c6993bee21910374eb12b1c98240773c7978a58cabcc1b02a76e9c8ea7e757d2eb2bb7b35937acb817c1d9df87eb1cd7b7b3c9b8ed3cb7de6ee25599f3f03c6d41075f63e3c12a2b1faad7efa1d7d2f1d3b22c66b91556dcd12af9e4d8bf70719712dc2014fad8d5471e3c2ba3b6bbccf9cfa3ed6502581786f144f6a68202b91bd66e8741905bb24e1c219c7deb8fb8b12836b9ee554e4aee3974cbf8077dc6f5426055f1dc6c18297eb2e829beba43f16ab754e895852cb4a0eefb5c80b4678fbda11b8ffa0cacf84638a85b87d67dec2d57df6485f3848e11b08ee65d3285371f1ce67ca677df3ce59b5b044c538411044a3257aad252ee3b02283c52ba8cffdc458920ddf995d3b6ce7035b4b308475adbf52deba29d73455eb129a00f00b4124893426e780a73ea01bc622e35e46929c10f81dc170f1797bbd4a69d5af68ee1b4b8fe02f4e575ee8649f007db9f06c31dfe3dee6f6b9acfb9b94d9db33fa808ae2e7a0f23da7b31b512356cb0a9c071d2ed2e8850764a7273803d97c185891d1c3c5ec577e2f1746352cf83411dc31349b5ea7c20c0a07766b8b40a115b8d264e8fd465ddfc4560ee9979d99d5d3e497bc2e291e4996e8cabff6abb88a711ec21fb3d102a95c6e911432fe93b79376556b2f9c495b9855f18c3ced28148d031c13c40688f985ee087416e0c7b6a86c19d7b00197c045213cef6140a4f9e1ac76c7a50f914195d86604dccfbc68e12e8010c4f11eccf199b4260ad33b28b0b879e7f232d1fa32b32d3212088678012642f6c0ea16d98b6bdcbdfb51e0369f4f097386250b01aef96b32c2d64eaf4026c05b3ccde0e324716eb3a72f67826fa46703772410a11197cbaf02eee6f3895c093c15764e1b02fa1b55e01c9c69286d4cacba6ecd65d4fe8fa38437ccde40620c428d341d45c98169bd52547732056553a4919a1206e28f8c002c1122a71393cbcb97e7f26e86b1e9c519e535f80e55390aa96b4aee2a69876b77aae7accce5244190b853db8f16047826ed40adf8f139112691ee2c63b1f86e3f6a7f13a2f2449b989028a488efbc1fbec19b98d0145c50e9b6dd6b54ad43d6ff332b3fd3271f0d017593a4192ad04755d562762a1ed1ae208af30ed6b4700775a64b2d3cc0c74f6121c4c32c757f98e3be2376d04d9e63b53c0d20ea7bb0f4e8ee31626163e8f8ee7ca7741160a05d92ab4b1961ee23928d285b1118316a3b6aed8b2793729eb243d16526883104deb05cb60f2d2c0e08149fb0aaf53c5d3eb9a684c382d4774c8e2a0b607e74556ea724469cecbf15d116e7c4e15fa5128512fbaf01ccd7b5e537d675e8a4cbc79377a478b3b48913c7cb390f8ccba5e4ae83eb270649869cf497da0e405e6b344682b7597e3908e2aaa5fda3be1b405974dd4de15e2a7978135ca9bd15c5cbff94edd85422741599d06b0b9af514f69156524aaa9ab700f3da3c65b66c3b43305064b4c59eab39b4cad47100e1e36653f761fbed52f11d87641b9c7040133ae13096cf739ae60e1a9a0851ce12323302bbbc8e0deea746e37177fd1972cbe0531908771bb4720de61bb07ed368ce70f7e96723f6b64e38ccfab2c5f5f8a4812cdb06f809a15784328432d9836df8f69dd9d64ec5c590885a387db1b66708611d19788923e1e5b16bf8963e4acdfb45c972abdb23cae9dcb6eadf4c529d205c8f7bd33452e2b62e490c5d6c2dbd5b2de8295496eb960e1eefb14d7df7301bf32ff49abd33085aee7daa763345c13c55af3969aafae358dfdb02ac6809dbe6fd4bafe2668f30f11f5a1eb3ec4b18796c971cef84bbe7895c34318f12d2aa25bac71c811e0f0374e92b730f03c3f6b3f28e137ff816761722f9dc3fbbf1f6994fe73f8a946c53de7885d69cdb95d5ac6141724c93bad50cf9e21bb6b6d18fab3052d8bff312f49efceeef1814118084f3f382e4ad7a0fce62040311e3af4285057cb1dd7751d37d0589dc35e0f5abb9c168464c320f1a9ecc4fdda94fe1f24fe9cc12c5ad8643db731f318913d6e44ddd28c39cb3cec0e19326e4f029619a0697e6135ea0f0a85a80e9647accb28f5380f4b186e17ae98e62006cdcdc989208d55b4db91bb6786de66655970abeac8cd5f20f0c69f63183597707c0e58fc3f08fc7c5943d4df9234cd7bdea4501521358d6f29f3a37719b89ddd0cc67a128818f997ba47eb7856b78f148246181960a4b3dd34e5c1250b4de5421c8855b475b181b3a73bafac0d9c709a18810323748183869306dedbff1b813fb4d2b5199e418adb1a28e5de1461925e82e32995c8c40704cad5351bbdc2005d418cd5ffb22e3d6080380fec752107bc307b4d83935589d3b1f008add679c289430804e53b3c257967c372c39b6bd1922bf061846769c891662ac11fff24f0f5733af337b8e5268bde33fdcde17ae2a8d116273b6aa3e06824ad0df4be2485a519e00bba85b6f45f24aa8308c90d02d521b8191066c990040fb2ea3c77b36f71166ca73f9013ef7b00f371db17d89b01fe711c3a89c2371d8b95d1d87f10f87acef6f9170b6996e14a61f9ab121432c57bbbaadb550b631157d329dbb557b545f45a8c1e86fcbe1dfc01abc2e49a4f591ac98fb31837c8d61f760c23769e966e944090a58a0ab652bce0b64e373e18fe809e983d56d3008c342d8376a782f5abe6efb62306727f12f8fa20d9ff41a26445eaaa1fd8e69b7537db07cfca2d71a9d893e39396bb8e2d67a36399ad1d6e70d0df5f4ce35f835027740ef1bb00ad9a6480ee90e1b9b23d9d97d99483b795e7c7f6f0b832adb55db8c3fbd9d1d50ef7cd36dd58f5993429fb17814430705f15173737ff165349dbd562bbac69074684c1d87b3ebe9b54642a791b68632776b971e2a5eb927486103948bf173da0f093d51bdf0f6cba085ccb31e43c580677877d7623ad0a3ef79eb65438e64687bbe7f27b7f6bbde7d086f218f9fdad836c70602f9a6791e91f8a980eac0048cd2cf8c172e13ecdde9881db517512e0d3d779e6fdbcf4de17e61c56af90658c7239c60797c2e917ec83662f31f775f49c5ce4890fa56dcff666db7b8e48c02fb11d933106e8e1d91aea2666e51de7ed2381ff3432af57e6994edc6e5bff5b4693a2f254595c7668cf81eb18ace13e88d475ac4dd63ceaa3f013dc6e575461a21d9592b052287bb6b4ee3dca322aa599659ce34278c9e228a2a4ca010a2c778bd82470d1b12cc09e741813f0b623521a973d36f44bf967d234c3f40f47cf65f69275d8f4408cff70190acb0b07a8e5896ada2a1cda843d3fbb60e90b0bcfdd142133f70197d7d3a913310e32d9243d51a31038c6bf10d34fbb379ca3e4d1d0b96bd9d62e77485705a8ec510d1068d29472db9c648722c489651149abff45e03b1bb87380634ff6ddfc87834cfb905e19134b40b57b6ffa3d66a363a44f0a6f53f883ab642b3f07d3116bfb515ab9e9b8929c0a99b7b4764bc5b7b2f7355dccc358a06aeb4fd72bf7a42b53367a6ebbef20bcfdbd6fba132a122f63789a02ddbe8f8a4e04cab153c494bb7dd7ffc9c27704aaaf323327002e4c4db76fb1d921152e0f2ecaee614fddb86c4355b4c02d2353f86c1297a685414afc244f9abf0cd705bb5eb6f938e22526a6806777cd1f461332edebe19d24ab48d896283b1e03aab3cd89c0af720db354720b2639f357cf8bf94f0aa5480a511d8e81bb8765ce6f4d85591e7e637377ef52b50f55c6e6e8c09881533fd2b407682ceac88a9cb7f43cbbe4cba55686e0dc5655d5ef7af95a9ee6e386f213b8120e88c78885ba24a1eaf1ff26b04120a4cb0e16eff226c5c1ffc945b6cdd630e0f644783e4cdb96da01e214ec7466555898623c6e9b179ce5636d914b82e925646ba8acc859c6eac17d138f056d0a007107beefccfbe8ce8789ebd78eb113af1a8572db1eed4c552e016c7f1348190dd4c06b71ee3eff3c28f87f30f14d3de4f86f56e4c6ef9c314f8357ba02c29bccb21e3071c15566a52d4c6afcd2e2364a6b30cc4e5f147e4e0554764cd6643744944ef6500c4d2514eb72fa21c9a24cdbc632e4c7c6c82f623cf8f1e95c67c8f29f374d198e5040f88a322fffd365f0341c3a6f9be389750ee83f2ec71619a9e3e07b5f15d6cb42aad196192785d8731acde628e15247d4ca461f82595ca61c7008fa8c41e84426710870e7afee13a80f81e345ae4e9b6e1258af28c5c9d012c71c7f1128cb7a5d57e5f07366397c5538db86e73ca37ffbc417a021afd19e273050096935ae27e0883dbe4c0ddf6745f00fe7b6f4455eb1094067606940993e2c4a18239974d59e605fbe6b039b648a6e12cb3869dfd4768c275e4caba69ba9d6289f3ab5a43ce594b4780edd27a327f23c5ac8d3c2df1ab5af5e0a82ed7f7190e8a7362110a79c810b2bf35ad63dd92e0cbbae52a587dc79c4683780110bbee2ec77cbb60a2eb0364556e057cc62ebe8cb71b1965404fa71276766460339cfb28376919350c5fb2597ce6565db267d48fb7ec4dd654260ce237b5f1f025f8595336ed99db122de83ed28fed325be653c0697c20c599013105b2b9b126b61e5a2ad24336728b90a138c836d2c4aee6e2db2bc2c6bc160bbec343a3426592c5edcc26b42d776b5ffb3562241dea16b6857adb4a61851f6224a17271b3977f9675ae22e8b5464d1c3ae5c61d83a5af334c7c35babfd6bff45e11be6bcef083a4e46b001360efe198ce1b21a5079d2e0b1f9d0778647391495415c50736c8d95de7381f00dac894348b9db8140b1e81127e33d07f10c4ac636e81624fd13f7e969bfe694bac82279b2ac735fb409a17b6a8be2136cc89c610f5ec50ad9686551fc7f13583022c7d5b492f8d4bd1f6c126e9de3b86c5366b03d1c42e26278c477ac34b5edc9359ddb3e8e541844529c88a2b10d55fdce5a96125c37eed166c86c09771c0929bae289838cc78fed7c08544ededae964baecf56cfae3498e6dc18efb062c9cc843a71bc8ff8340b6120515d3960707490ab40d771f16222a2b516a5954b6f3b75481986f3f0ed9ce7c30cb470a7551ffb4736374d67abc55df86982ad43e1505dac713314c71abec9f040a3f6555a9f6aa199ea4f9d96558bbbb32708210937b47d8ec3911fa5fb08d27e68cfbe8610c9d4caa851351fcd9b712e8b1d7c4f78e873166a0123a0f230f6c23dd645c033c2f6e9899a81d785feebe7c9785845667ebf7079a4c8920c26aa9733e9c9d3e747d08948712b807e35dda738b48af2e7cc83ac7ccd2e93b7676f850bcfe03d2701d5d60bafcee49d649551cc14ad7defed474199b30f1c7992aa323c9c1cc964dfbcc607297f13c89c1df6fc019f69369e26d249b2775f0da60cbc861572ab7a4858786be5f74451d5c94c06adf9d93e0419723716bff8240cebc614847175676b79c32f2fb3fd828620de1022f98fb7412e2a45284ef11fe51313dd35ea3d475ab22a7278121adac65320aa6519cc9264349155ed4036d7ae9ea53e73de9e62329986bde4c9a53b7288cfcfdb27f0c4ce4a72ead0adb68826c927d0eb7bb7de63ccfc0ec3d91f2b40d70e1ff1b77737dfe3d4a0d7519755bc229e75b014b0ed292c8a2842c0b6482101145e0ae72535419b889ff32b78b5ac108b9373b53f96cbfc7b8ee988e8f7c2a5e21dcdc85fbcaac8ff98cff4e0f8179054bdc598a7e2ca1f100cba5cdfbbe6455a73d69ac7653f5b03bff43447936dfb4f8451688efb87a77c2b4006675f05bac9b8dc25259714e350bfd0dc692479ea790e1de715718b8c2c9eab2f3ecb9e5c2abedb11dcab787e0e9a37f913c9904d3af630bf9432050c87ec317d9269e39a9238388c581e7cb3058cfbed650753efb1fe952dade16d1802cf1ddae79ba894fb880e7bc879e0beafdd073df39b7be02bd30ff2920063fec39f5061c9a05d9f0b798ba3d96f186a9e41963ba5b407b18d3eeb1b40d5026bfc41da84b887ab87f7150dc446e7097116d0f378f528d353237f8ae34dc916ef6deddcb396c67e57d3cb7fc6f0279feeead304ba6578f01469e4d16edc23dafbe1f78e8a3ef3c1b68a99560aa8731ed7b594300612e4a7773f9776997af902e7566aedb0fffa26f57921ea19c7ebe141ad5c88c7b3ff0f463ff394bb0009cc2bd0cf9bbec77db1dadbba7d60c216bfee92f1a397ff78e1b07a4343179a8a236db8d5f854f685f3fc4e2041c3ea02efb103c0f4665b2dad49524df9fe8ee09ed9216ea248decfbd5d19a6ff09238f8f1f63a85bd8ce7eeab76e9cae40bcb1e31659605f8c76c8490c2ce4e6c46f1d9eb1f1e5f0aad03d76ac4a91a19f9df6fda53c382b8987cb092a7455058a9a36c586b2530b86f594ddc163c14e99e773593c903c4382f2642533e54a8587469f5c72f4cdfdfec098b1acfee33eedaddcdb316d6ee80c6805706423a05cb0387d6c1bac967ffb0a57c49061e7f66cba41f8f331f2003888bd693aad7b35fbf37fc69cb732326d6a3e4d079dc979d25182e3f953d94f472ebb6a54cd214b3481cdfdd44bf967dffb885fdd784c61f2d601b45940373b0ca889c9906e1f57342914507cbfdcef0e1ae0391e33598ee08f9fb5f14c2b60335c65e353de2935d41acc28a2f84f2b5613c8118000d5b86c4b37640c6c5405bec95938ddb52d8959da949f1f47e4d1feda394feba757583df141ecb4d02e1076f58e51ef484fdd4c13c9a7d9e3c86fb7cd6991d470b0e3b9ad2b07176ef2f3d241a5d643dc39ce63ca5988eeb5c160f8740a5eb425b650c7bb754431487b6a6f48d44b5825b74e5b696c0d4d444d7f744eb9a63fa16cde93138c977f024151151fa5d0869406cbb4b23ba34d88cc70292db6033ebee6097dbf4130ccd78747f5328e7a1ee1c8b94b1ea94ddd355adb4e5b21c81bd77e730cdcf4ad23813baea241d31e657f96bfb0cafa9e74bd941dd864b0c33eda94ef671edd12f528279e4004514c611d27f87138a31c6e158597dbb8ef07dae47ec7d4248d760c67931769709f65f6f21bdf9f71c8f55d8623a6d95855db20b66f2dedb3277c39a965dc6a2779c8eb878a801b52eae508b5c9b3eae2259d0434617120d8f4310917c408cfce132b79e21a999c8c0f10674eabb512490397c13f6a3ab60090be3ad87253d3abbcf30b6eb1d0fd6fd838387b6908c32af0b50a9db2936e5e4721665e10fadaca509803811384b4249339e6c988be1d0b6456d66ea51b8162714b6e40abe14eef952708cae0461d95138c89ea7bb5f785a71380575cbd62ec0eca1ea01b33348a808a9eda6e9acc21ccabf38085334ebb4265c8eecaa954df83a3fbdaeb72b33b6cc1ebaefed6b4f6c2430d5bda44b430d890c951c11a36d31299f2ccc079d45059c927c46dbc3a604203ee9d9dee785f3565cde7023ce11d4cda307bb7b6e0d74af0e47dbed6d3b79138ec556c36efe241066b7bb35b934f5a3ac37d6d9214e34ad1b6ea4e166d1d885717c6f80d4b59d740e1c95576ad6543d91928a36f16f0f94491445d19cf61fc016c1dac20cc1ae22ba33137e877130e61eba81c75bcb2e607f1ebe08abcf2d38e06febe7dedec758b9692c7e7d055355e7ad4dc36be83f7b2b745c3f003200a9c61eaf358dc0a4de60dd94a876f3d0b6cf2da6928ec70ff2c829198dda229afef17f3f1e82ffde3c3465b80309ac3ca74220a4708561f3e768de32380aa50b8b35f76479cab15b20a7874358d3177d1ca3fd3aa41c56577a9d782a417b8baf486bc78f2e2f620231d94d1d714873577169a2ba95e7f8173d0d27f14d5281e4bce4ee1f4bf2098ebe5da0b808ae7e09d2f19bb13abb8381fdddda7d07c82fa5146f8fbb05220d53c8fb6b6a61495b20c67eda41300fb1f9cef8eb4985ca176effd45d80b27e6a7135d02e97de24afae67f172955e5a1c225b1a74dce251ba590553dca3ec69266fb9658fd54e5d0d353d2cfc06dad4cb8353d46c08a0a3af80b3b93b0c3c85439feff3349226ccc1ceceb7e77d67c53dc18cde365c0034087e1d2c69537f7708bdad6c862267a6be972332653dd9bcd8da708feda56310db678850b22a1199afea4e24dd222372ea4775006a5a636e695bfaae73fe3b39387d748f8e4288234605f664fcd9cbd22ae04ca6b6c21e7cc733fdba36e3b44b69ef5d63725bb6dcc5004b3aac9d5b36021a5f7cc51510691797ddb1d6e202fbf6299df36d4a3b1c4bda60bd3ea35342adda4a85aec2a16847b4c0a4584d0a0fea065770610a6e9c7ef5edf10e229bdc83c982bf7639a89bf086dd790160bfadce630f9cc5aa9bdc9efb72ba935557609ce96cf7ce1df0156c72bf8ff34b0df5c0dd581cb86ed7bb4e670cc6aa74b007f3a58d096961485a52aa4b126615e72d11383d39c1e4dc63c610b670d9a6bebb3fd8738ff9984f84c48d2ff00f9231800eca60c8d632ca5cfa71682be3e7a5b7f91b1c443033dd6dbb0fd6f46c12a6250db3377e1b6c2fa7957f461579a4a17491f3c203a20569c2f545d9dedc31a6ad259f6196d8fffff839c92e69b6e5486c8b842a8572bee40174091aba303deeee71f7d16fb0d8288d45ec9e42502b56f4de16dbc18e0d708515cf535a6473c7db0dceafa3f387ab469a46ef6e4fd6d961860caebaa35ce7d9df85d4f0242783eb38a1cb7010a1c8bb69f1fb95ce65f8da78a38d519b6adc9602dbef5abbece588604d10380fd004969593a57ea493b3a71a422d9cf80bdc7d260b5306f18345bf6c70e1337dc5622dc00ccc08d12664b7033de71a2a7f70fab4ebf6aedd17078dec20835dd9a4a36f7896f9911633d08c73c55fe05bfb7bfa1c529ece318ffbe165b253e3a04fcd727b82bf14dd6a5f854834d487cbcc3a9f1ce192a28943480de33e92710c8fc66845732ad8d19b01b03f804523a79242c63524f711e0ebdd00f237dcb643ddfd359a708d366c71625892e1671aab113fc725b7d309f707a1bab5ca3bc72da4f12406898eae8b4bd48e7b4fc8e5938b5127737c3cbde0549e8bd4de7072dda8f1e01453694aea72cb08cd38cab28d857e90c3592600652d8ec5f97b39da7638c71981a16c455cb8769365ac81fe1b4e02776058e9f2614d5709efb5882de795737ff8aa1e6c9d5c8ef8721c27dd6b9b44f409951476c3ac2cec81955387d43bc4f3109297f8ca5cec3c3e6c392155932723bf6494e7488fb2fa2544d9242ba3889a2540484773f2adefd3784f820d3bc101cc5a3ff60e1abb1ca15b8eae5d5ac74cf8ee6dcfedd67148c3ca01017a9c00aff4dabad28c72b0575a121249dc22f65ce5fcb289060f1a13b4b0f4b071fb6e8a9c62b0a49507dc70e5e1938f799666b1a32f752f8a9f180344b4b42ba774a620e326e3c9feac7e3f7c26e57a90e587b33f46e8f5d94f0bf34ffd86e0776797ea6274f50557b3ae2908e263ef2d8cededa72b3da4c32b7d21f45d073b115ccb799e4987cc62934f446b89b0b8a53d62f06d6985879d8fc7f5f17865312a3d958febf96e353111aa116cfb76c4b5c3b14f0382c200b621366a9ac2fa6568d9ac282bfd3c5cece9b8be4a8eddb60e685d563cbe8af1f8ca69e1ab2e735c42767fc2ec27b730a50c03b4a5ef3bdb8d43e2c54f8eec7f3e16efe009e1cba065b774f189d63d9dfb521e901d69e0a462516b385d5bf02ffecd87a9aa32e7acb4a9f0035664f98ceaf92ec33ffc37974766fe7830b5f47f3de473e44df8cdfff9f4f42ab946f98c4ade22be517cfc7c876f382099956cb5c870995f7fe5b9fc2a2ff59b3cd71ff374f7cf6fb3f42fbee04eafcf43d60c65dfdffce3913eedffff234b6ffb7c117fccffcadf67fd7f68a236b0495883470000000049454e44ae426082"
local backgroundGray="1616162f032f16161616162f1616164f2f2f6f6f6f6f6f6f2f164f4f2f034f8e2f2f6f6f2f1616036f8e4f8e1603032f032f16030303162f1603034f6f6f8e8e8e8e8e6f4f032f6f4f034faf4f2f8e8e6f6f03034fe84faf1616032f164f2f030316164f2f0303168e8e6f6f8e8e8e6f4f032f6f6f032f8ece166f8e8e4f030303ce6f4f16160316164f4f030316164f2f0316036f8e6f6f8e8e6f6f4f032f8e8e032faff66f4f8e8e6f0303036fce16162f03162f4f6f160316166f4f0316034f8e6f6f8e2f032f4f16036f6f166ff6f6af166f8e8e1603032fe84f162f03032f6f6f1603162f6f6f162f032f6f6f8e4f0303032f1603afaf4f6faf4f16032f8e8e4f030303ceaf032f16032f8e8e2f032f4f8e8e16162f036f8e2f03160303161603afaf6f4f030303032f2faf6f0303038ece032f4f03036f8e6f034f4f8e8e4f034f036f4f030316030303162f8eaf16032f8e6f032f166f8e1603034faf032f6f16034f8e8e034f4f6f8e4f032f162f16030316030303166f6f2f038ef6f6ce164f162f8e2f03032faf03168e2f032f8e8e2f4f6f6f8e4f034f4f03160303030303032faf2f2f4faff6f6ce4f6f2f4f6f4f0303168e03166f4f162f8e8e2f4f8e4f8e2f036f6f032f0303030303038e8e03ce8eaff6f6f68e6f16032f4f0316166f03034f6f2f2f6f6f2f6faf4f6f03166faf164f16030303036fe84f16e88ecef6e8ceaf8e2f16164f038e6f2f03034f6f2f2f8e4f16afe84f2f032f6fce2f4f2f0303036ff6ce2fafaf8ef6e8afaf8eaf2f03034f16038e6f16032f6f2f2f8e2f03afaf6f2f034f8ee84f4f4f03168ef6f6e82f8e8ee8f6ce8eceafce4f16038e2f03ce8e2f032f6f4f2faf16038ece8e1603afafe86f4f8e6fe8f6f6f6ce8ee8f6f6ceafafafafce6f4f032f2f03af4f2f03166f4f2faf0316afafaf034fceaff6af6fe8f6f6e8f6e8e8cef6e8ceafafceafafce6f6f032f4f6fce8e2f16036f4f2fce164f8e4f4f032f8ee8f6cecee8e8f6f6f6cee8f6f6ceafceafcececece8eaf032f2f4fe88e4f2f034f6f16af2f03032f16164f2faff6e8e8e8e8f6f6f6cee8f6f6e8afafcecececececeaf032f162fe88e6f4f034f6f032f03036fe8cee8af8ececef6f6f6cef6f6f6cee8f6e8e8cececececececee8af032f166fe88e6f6f16162f03036fce8eaf8eaf6ff6f6f6f6f6f6e8e8f6f6e8afe8e8e8cecececee8e8cef6af162f038ef6af6f8e2f0316036ff6f6f6ceafaff6f6f6f6f6f6f6e8e8f6f6f6afaff6e8e8cee8e8e8e8cef6af032f03aff6af4f8e6f03032ff6f6f6f6f6f6f6f6f6f6f6e8e8f6e8cef6f6f6e8aff6f6f6e8e8e8f6f6cef6af032f038ef6af4f6f6f16032fe8f6f6f6f6f6e8f6f6f6e8e8cecee8afe8f6f6f6cef6f6f6e8e8e8f6f6cef66f6f2f0316e8af6f8e8e6f03166fe8e8cecee8f6f6ceafcecececee8cee8f6f6e8e8f6f6f6f6e8f6f6e8aff64faf2f6f2f2fafaff64f8e2f166f8ecef6cece8e6f6fcececeafcee8e8e8f6f6e8cef6f6f6f6e8f6f6e8cece16af2fe8f66f2f8eaf4f4f4f036f8eafe8ceaf6fafcecececececee8e8e8f6f6cecef6e8aff6cee8f6e8f66f038e8ef6f6f6af4f6f8e4f2f2f2fafafceceafcecececececee8cee8f6f6f6f6cecef66f6ff6cee8f6f6ce16038ecef6e8f6af2f4f2f2f2f2f166fafceafcecececececee8e8e8e8f6f6e8f6ce8e8e168ef6f6f6e8f64f03038ef6f6f6f6af8e2f4f160303034fafafcecececececee8e8f6f6f6f6f6f6ce6f6faf168ef6e8e8f6af0316038ef6e8f6f6af4f6f036faf2f162f8eafcecececee8e8f6f6f6f6f6f6ce8e4f6f8eaf4f8ef6e8f6e81603164f6ff6e8e8f6afaff68e6ff68e0316168ecee8e8cee8f6f6af8ece6f6f4f4f6fafcece8e8ef6e8f64f0303038e8ee8f6f6f68e2fafe8af4f4f0303164f8ecef6ceafe8f68e6faf8e8e8eaf6f8eceafafaff6f6af4f1603036fe8e8e8af8e6f0303164f1603160303166f8ecef6afe8f68e6fafceafafafaf8eafafcecef6ce4ff6ce6f2f2fafaf8eafe8af160303030303030303164fafafe8f6e8f6af4f8eafafafafafafafafcecef66f8ef6e8ceaf8eafafcee8f6af1603034f2f03030303162f6fceafe8f6f6e88eaf8eafafafcecececeafceaf4fceaf8eafcececee8e8e8f6af160316f6ce03030303030303168e8ecef6f6e8afaf8eafe8cececeafafe86f6fafe8f6e8afcee8f6e8e8f6af1603034f4f8e4f0303030303034f6f6f8e8ececeafaf8e6f8e8e8eaff6af4f8ee8f6cecee8f6e8e8e8e8f6af6f2f032f2f6fce2f03030303032faf8e8e8e8e8e8e6f8e8e8eafcef6af4fafe8f6e8e8f6e8e8e8e8e8e8e8af8e8e03038e2fafce2f0303030316cee8af8e8eafafaf8e8e8e6f8ece8ecee8f6e8e8e8e8e8e8e8e8e8e8e8af8eaf4f036f8e4fafaf4f03030303aff6f6e8afafaf8eafcecee8e8afe8f6e8e8e8e8e8e8e8e8e8e8e8e8e88eafaf8e2f2faf6f8eafaf2f030303aff6e8f6f6ce8ecef6f6f6f6f6f6f6e8e8e8e8e8e8e8e8e8e8e8e8e8ce8e8eceaf8e03af8eafafaf8e030303cef6aff6ce8ee8f6f6f6e8f6e8e8e8e8e8e8e8e8cee8e8e8e8e8e8cece8e8eceafaf4f8eafafceafce6f032ff6f6e8afaff6f6f6f6f6f6e8f6f6f6f6f6f6f6f6cecee8e8e8e8cecece8e6f8e8e8e6f4f8e8e8e8e6f8e164fafafaf6fafafafafafaf8e8eafafafafafafafafaf8e8eaf8e8e8e8e8e6f"
local backgroundNative="292421252423232a30242526262b282a24252525262625252629222224332524252426262625353e2a2d322625263b3c3b3a3a3939393a39373a393c33253a2b22222542382941252f262323243b3731533523252c40262c3c393a2f2931232423232424252235504e442624434c482e25091207040500464d0004040c37213402050505040405030a20050214580a060403040404004d8f4e4c4e00054782818180808081818282807f8183711c641f01030a897603a32f1b0c030600758732f1a1000519713c52938a8a7232570e070503030306003ae7eedf340091f6dc4424071a06020200316006000303421d330b00010000000001011e09040c521f00020100000200197b824c5b2c587f87858484828486868685868683848b354d310004015f9e008e7106140004004ac128ccf4430005668d7493918b904f482d0004020000010105aefbfb790048f6e945240615050201020867200005003d3a221e000201010108050012161a0f39380003010101010106628d4268888883848587888685868687878585827b8d46414400060047a61b53b81b190104001dd94498ff7000022d8a78778a8f928b5387981a0002010105004bf1f8cc0f07beee452504220b0002020050450005003b4c2e400002010200241300141b1c1d355a00030101010102002e8f7765898685858387888684858584868481895e7d592b550003002c9d511ad73f1305030208d17a76b27930000e838c829190919154b5ed290003010203000dc6f8f4540070ee452700281c000103002d5b0104003a6c1f470301010100131e00051a1d30256f1100020000010200217d7e737c838588785a87848686868385858388606e75265e0b020022a07304c182070c000400b4cb2880fe9300044e958f8f8f8e9465605a000301000101040077faf9a70025d04b26021a1c000202000a521f0000297a264012000101000630040215134710682800030c0600010402628e7a7a8085897a558a8486868584848483896052831f521300000aa7680293c61e110007009d9d3aecfade240036998f918e8f947d4a52000301000100030028e5f3e22b0094512602161d0001000100593d00002e892a3c2200020101002e1b0018114a1f684400001e22000204014b82787884868a73538a8486868487868685867b4880242a1e000400969f1365f23e0d0305003d996fd7f4f976001072948f909291925f5d150002000101010502a7f8f77a00474527001f3c000100020039620900259357223000020101002033000b146027586c00010f31010202001178838584868874548a8685878585878f8d8886356d432b1d0004006edc323cf5730006040072ff8ebcf7f8cc10004c9390907c809864613400040101000103005af9f9c80d072927011a47020101020015711300288f6c254d00020101000b380908184c3749821700052d0d0001000960878685838b7a578786868386858c6646518344665b242a0004004bfe6e11e9c40a040303b6ffa2aafbeef85c00208d908f6a839584705704030101000102001bd9f9f4490026260211570a01010101065e3b002b8987404e0f010101010149220015665c3490340001221a000303003d8d82888c9261528a8688878884360300036c5d4a631c3e00030026bba614899914050015ceffc1a0faedf8b30310809b7580928f8f6c751100010100010104009df9fba10026240307580f0001000200494f002e878f48321f00020003002d420015787a35894e00000e2703030200207d868489895b4d8e858486873600030500376d2b641e3f02010106444b0e27582204002ee7f3e2c2f3f0fbdb180052625692918f93837d32000201000101040057faf0e0291e240403481200010003001d731525878c61463b000300010014560412787a41876a0a00023a250002000564914a59905c5b8a8187892f0005010004052d2860213c020001018dd3702ce796000060d9e7f5e3f5eec16e49031a191d86929191888253000201010001020019dbf5fb7316240500483300020101010c7126238b8a784f41000300090e004c18198a8c5b7b87150000264a0d00040042913f50935a718c8f895d0c0103010003020e1a65193806000200abffca22afc80d02bbe3bac7a9804b220e2c0500382069988f92928c6d0800010100010105009efcf6c331240600474a000301000200455a278c878a51410a010014370039382e8c896f7a8329000017592e0006002a8d444e925d7a9391302522000201010001020b5612270900030090ffda4a98b4240d99744776410e0000010003005443218b908e92909b4f00040100010105005cf9f4e64725060038781800010003002d613d8c86896e6314000006620a194c4b8f8a7875914800010948560502000e7548548f5382902f00122701010101010101044917230b00030083ffe86eb7a30e34a16d221f0101020302020300437000399091928f9e5a000401000100040027e7f9e546250500277b1e00020001000b7a8a86858a785d24000300663800568e888887888f630401022364260003034858818671803700020b400a000100010101002c1123090814007cfaf28f666243b482130000020202020100020026791401699990918256060200000100010106befee345250500168164070000000201538e88898a826e470004004e7f00448e8a8a88888e6d0d02001a4e58000400235f85868737000503022a12000100010101011d0c18041a3d0077fef66e56bb4e20000205060300000000010300066d2c003d96918f8d7a0e000000010001030088ffe245230500137c871d0002010300307d888a88857f6202020025b30d18838d898b878b87230000194d6a0f01021a7d868b4700030001001c15000100010001010c0515002c600074ff8e7a9c6d0800030604000010548e2d00030200612e00014f9390938b30000100010001040052fae445230500086d90490102090c01106c89888887907609000203b74601718e898989878f3d000406416b3e00050a758c70140001000200171a00010001010101000117003b840086ab85f74b0003050100022475c6f6ff9b00030400484d0000188393878049000100010100020027e6e74522040004658f6c0c00111901015f8f898787898521000500a38e004a8d88888a879054000400365b330005034d8a2f00020001010010240001000101000001011700439d004481eb6c000303010847a9e3fef8f1f3dd1d00263931650003045a948b956c07000101000101000ccaeb43220403045e89862d0014270100338c898989898b2d0009007bd1022f8e888a8a878e6b0103002733291500003c67010101010101000524030001010100010200250051b90028e26d000604002179e8fff7f1eff5f4f549003063216b0a03020f76978570110001010100000400a4f14222040300507f924b000d270100287d797e87898d4a06270050f23411848b898a898869050001090b7c4f0000244a000401000001000315020001010100010202150075cc02b49c000803010044c0f6eff3f1f2f5f1fe68001e77266b190003004f9e79731e000200000000040076f242220403003d74857918052c0500076182818a878c5f0437062cf577006890888a897a590b0001086a6a780001103b0300010101010101180b00010100010000020200aabe44c210030118560e27dbf6f1f3f2f5f4eeff8e004cb44a572c003b612181816f40000201010101030053ec4622040200446f75942b00390c0100528d868a898a7a064c270de2b000558c87898c72310f000103926e92120004260d14020100010100160f00010100010000020013e587815000001fabba241be0f4f2f4f1f3f0eefba73358c06c3c3c00a3ff2c4d946b5c000401010202040031de4822040200396a68925c04351100092f878985888b8318365100cae1141a8688878e6b2620000c00938d88410003231e3e0301010101000e0b00010101000101050076ec4a5e060011b7fde83f17e4f6f3f3eff2f3f2f8aa627eb37f283f00366a072c8f74690b0201010303020018cb482203020025695a8d780b3119002c346f8e8787886d25288700adfd3d0e7f8a89924f0a140c2f007db06f6f00021e27590700010101010303010001010002050037f2a87329000032edecfa5520ecf6f4f2f2f4f2f0f6b17d86a5802e480002000100697a6a0e020201000210010bb44f22030100216e43878b414329003656528d868c83553d1aac0890ff77005f8d86862800000d3e0058d35e94010012236210000101010001010100000100040018cfe894970304001cd2f3f2413bf6f1f2f1f4f5f2f1f1e39c7e9ea42639020400030043757427000600244e4102029a54220301001a6536869257473d001a69398a858886363b0dbf3077ffad004290898214010300530e44e566aa29000f167828000200010101000001000103010caeffabba680005001dd9f8e71b63fff3f6f3f4f5eff4fddaa192a4b541290c062508001066703400001acffbb309008354220300000f6b367f8f63453b00047a477b8b897b1f320abf6460ffd5122b8c8f4802010300682539e485af5c000b088b49000300010101010001000201059cfdee99d4250017167ef5f8c805a6ffeef4f3f2f6fde7d4cc9c86a0be604b0f1486170002557945000017c9f4d929007353220300000864306793624e4600008a6252908a6c0c3b0ab1995efdf03a0d8847000201020066382bdfa2a181000a0d83670003010101010101000301058ffdf7cdacca070089dee4effe7d1fe6f7f1f2f1f5f27c494d4bb58cc8b391440f010c0302002171530005002538a4560070502203000102592a4e95634e4d01007e9f408b8f5f00270cacc46cf7f96c052e261c000203007f5b22e8b697a60406008494000301010101010003010894fcf0faa7dca20012d3d3a2f5db229bfff0f2f2f4f76768dce57278b4cca286190103000102020751710700010200988e007c5423030102004d2d4a976a505100006fd22d868f4a002712abe186f1ffab001e721400010300967a24eac298cb17000083b900010101010001050011a0fbf1f1eeb6fb7c004ce0baace14760fbf2f2f4f0ff9360f7d4f7c048ccdda4af430003030100040024740d0000030097f4c3c7492505010200573d3e94734c5103005cf3476f8e34001208aaebaaffda620056640002010100b48f28e9d8a4e53200007cd70d000101010304002bbeffeff1f4e5d7fd5b002688d9942a53eef6f2f2f2f8e754daa77ccec46db2bbafb34f00240c0002002ea6a614000203009bfefeec4424040203003f413192745d60070050ff67508817000100adffad7b6096223454000301000ad8a02de8e6a8f45600007ced1c00030305000660e0fcf0f1f5f3f0f5f543001b54f56870f4f7eff6f4f2ff91acc564caecb6b0d9ceafa05f00391600030059fcff7a00030200a4f8b5be4a2b10000400314a1f8581705e050044fd9b428513000108a2934591e9ff4b15470003030030f7ad35e9e8abfa7b00007bfb360006000032abf9f7f0f3f3f2f3f1f3ee3815c8c6d7b6fff5f2f2f1f7fb9b95e35087f3ec89a5bfcab6c071006f470002020357df5600030100adf4275f53362300040115481a7d8270730a003df5c5366b0b0002044798abe0f2f67a0a3c0001050066ffad42f0ecb7f4a6010085ff4f00063696e8fff2f2f4f3f3f3f2f2f4e75649f8f1d5dff9f1f2effbec8c9df88e75dbe9cf95d0c3c1b2a876027c69000102000b7c1e00020103bbff3865573b4e0103040d55217c8b8d760b003aede9434409020018d7ffc8c9f8ffb1144702010303b1ffaf52f9f0bef5d415009cff7043acecfff4f0f5f5f3f2f3f0f2f2f2f67f72fff3f2f4f4f2f0fecc76b9f684a8f3e4b2ca84b5b7cfc3b68b0f8e7303000101087a340004000bcaff4b7a57335a0e0105024927768c8a780d003ef5fa531705040035d2ab6a566d745a0d2102050054f0fea768fff1c3f1ea2f00b9ff9ad6fff5f0f3f4f2eff4f5f4f2f2f3f0ff9394ffeef4f0f2f4fbab7de2f2618fffd5a783adb792bdbbb9ad87269c900e000200097d3e00050015d8ff5d9255214b30000601241e6d888c720a0038c58f30101201011f61818b86b9bca9231409000494f1ffa391ffedd3eefa4b10ddf9cce1f4f3f4eef3f4f1f3f3f1f5ececf0f8bdd5faf2f4f3f1fea68efacb5c82eab69bc1da95bbaae0ddcdbf812d9f8e1a000200057c3c018b9c33dbff70a853212e370003000d1963908b8214001577c7a8201b03057defffe6c5fffbff6f0908067cacaedd98b6fdf2daebff613efce3cdf2f1f5f3f0f3f3f3f3f5f2f8c6def4f2f4f4f6f2f0f1f2c889efd28ec1ffb589ccc8ccb19c9db5d7d1bd7c49bfb138000300057f4010e5f460e2fd89b95022264e06000107044d8a885207002feafdd825160018dfffe1b07b8c817f3b000045d1bd9fc09fdef7f2e8edff8487fff0cccdf6f2f4f5f1f1f2f0f4f3f8bedcf9f3f3f1efeaede4e480beedc6e9ffc275c9d7cdced2ccbaced0c2ae6f75c3b654000400047f4400525447f5fb8dbd522e23612100020400458972580d003be9ff8f0d21003aab61290b020000000004020f10025acadaf7f7f2f0eff8b5c2faf0f2c0e3f7f1f1f3f0f1f2f3f4f8bedafaf3f3f4ecebecdcec9971cbd3ce9e65a4ccc5cddbd9d9aedfdee8d487a3d5af69000400057b400004005ffcf88cbf50362c594b000202001f5e828717003ef98d65601f030702000002030002060204010000001a7da1b5e7f5f4f2f8d5daf7f3f7d4ccf9f2f2f4f4f5f2f1f3f8bcdaf9f2f2f3eff3f2eee5c97267938698c8c2c0b6b9c2bfc6b4bfe2e9c87bc0deaa730004000579320008007ffff489c74f40683b5f030103002582927c10003b8063fb7000050103070200011b120005002d503018021e89c9e2f1f3f4f8dbd9f8f0f6ecbdedf6f4f2f3f3f1f3f1fabddbf8f3f5f0f1f7ece7e1ded4c6b4b6c7c7cac3d7dcd5d1c4b8b0c8cab382dddcb17a000400087e280004009dfff086cd4c36753466110105002b8e8a7c0c020974eb670301010203000f5aa8e0be240003affdf17e035a4165c8f7f8f1f1eae9f4f2f2f6c2daf7f1f2f2f3f2f4f2f8bedaf6efeef1f0efece3c5d5c3b9d1d0d2d2bfc4cfcccccdcedfb2d2e9c8a9e4d8b0790004000d8621000107c2fee785dc4a3286414e3f0007001c859266060024bb4c00040303030041d6fefdf8fed38eabefedfc4b2bfcf2b27688d8f2f2f1f3f2f4f0f7d3caf7f3f5f4f4f4f4f2fac5cbfaf0f0f3eeeeece9d7e1caa8bdc4c3bcb6bbccced8d3d7d8b5b9e2c5bef7ebae7a0004000b7b1c00001cdbfad590eb47358c663d4b000505015b966007020a0a00050403000a0032ccc89b95c5f6fafbedfad2068efff0fdf6bebcdef4f0f3f3f6f3f6e8c1f2f4f4f3f3f3f3f1f6d6bdf9f1eeedf1e6e3eaedd5dfc2c4d5dcd4c0bfbfc6cacccdd3d8ace9ddd0ebf2b376000300167c1200003aeefab4a7f142398a8a3679270006004c9e65050201010303030059bd5a00088edecb8eeeeeeffcee373af6f5f0f2f3fcf3eff4f2f3f2f3f3f4f4c3e5f7f4f3f2f3f5f4f3ecaeeff0edebe7dbd4d5d7d5d7d6acced3d8e3e0dcd5dbdcd9e1f0b2eaf7dee7f6be7200150419780f010063fff09fdeeb463787904f734e0004011b6a29000202020300047cf6fcf4984eecfeed61dcfae9b02e2dddf8f1f3f2f1f2f2f4f3f2f2f3f3f3f1f5cfd5f9f2f3f2f2f5f4f1f9c0aafdeeeceae5e4e3dddadfdbb1a6c1c7c4d8d2c9e1eeeef1f6bcd3fad3def7cc630a982522640905008cffd0d1fbe54838898c5d57750b02030b311f01020104030d9afbf4effaacc1fdff90001f32231763e3faf0f3f5f3f2f4f3f2f4f3f3f3f3f1f3f9dbcffaf3f2f2f2f5f4f2f1f2737cf4f0ebe6e2e3e1dde1e3d8c7d3d0ccd7e9dbe1ececf0f8cbc1fae2d7f6d946032c072852000401b2feeaf0f2e7473987917e71821c000601213e0003030307a3fff1f2f4efbeeff9b06a755a6d96d6fbf7f2f2f3f3f1f3f4f3f2f3f3f4f2f2f1f3f6e5c3f3f4f3f3f2f6f3f3f0f3ea3e6bf8f1f7f4f0eeebded7d6b5d4e6e0f0ece0e7efeeedf3d2b2f8f2d9ebea33000400384b00001fe0f7f4f1f5e748367b8d946a644405020206060302040080fef0f5f3f3f3f6f4eab2ecfefcfffef9f1f3f2f4f5f5f3f4f5f4f4f5eff1f6f5f3f3f3f0c2ebf5f2f0f1f4f3f3f3effdce2bd7fbf2f4f3f4f4ebeaf3c5d4ebe8ebeceaf1eaeff2f2e1b1f5f4e2def3420007004042000046f4f1eff2f5e4472c508c8e7c77800d0002020103050055f6f4f0f2f3f3f3f4f3f1fbf5eff0eeeeeff3f2f2f3f3f3f4f3f4f2f3f4d8e8f3f4f3f5f5f3bfe1f8f2f2f2f3f2f3f3f2f0fb5fa7fff1f5f3f4f4f2f3f6d9c9f2edecededeaeff0eff2e5a9eff2eed7ec41000600433d000039e9f1f5f2f4e646302f789487678f3800030001020011ccfef1f3f1f0f2f4f1f3f1f0f3f4f4f1f2f2f3f6f3f3f3f4f2f0f2f0f1f2cddaf4f3f3f2e9f8cccdf6f0f5f4f5f3f2f2f2efff8e80fff1f3f3f4f5f4f4f2f0bdecefefededeceef4f1f7e6a8eff6f4e4cd240003003f2b000405b4fbf1f4f6e64643644b928e82916101020001050069fdeef3f0f2f3f4f5f5f5f3f1f3f3f2f2f4f5f1f5f1f2f4f3f1f1f4f3f1f5e9c6efeceee9d4e5d1bed5f3f5f3f3f2f2f0f4f2feb27bfff2f1f2f5f5f3f4f5f2c8e3efe9ebf2f1f2f5f0f6e6a8ecf4f4fcb204130f003e1c00060045f0f0f3f9e3443775227d92938d4100020101060060f9eef3f3f2f5f3f2f3f3f2f2f2f2f4f3f4f5f2f4f2f1f1f2f4f3f2f2f6e6efb7d0d9dbdee5e5d8baa0e7f4f3f3f4f4f5f1f2fad593f8f2f5f1f3f4f3f5f1f7dcd6f0f1e9eaeaf2f3f2f7e4aaf3f0eeff9d005ea50a370f0003030090feecf7e945388d565f907261181d060102030306a6fcf0f3f0f2f1f1f1f3f4f2f3f3f2f3f3f3f3f1f3f0f1f3f7f4f5f3ece0d9c8b9c4c2cad6e5d8957be2f6f1f4f1f1f5f3f3f6e8aff2f0f1f2f5f4f2f2eff7ebd1eef1f0edf0f2f0f2fcd69df8f2f2ff6f0077fb4221070103040016cefbede547376e5f1b5a31526e7a19020304030727c9faedf3f3f0f1f9fbf8f5eff0f2f3f4f3f4f3f1f0eff8e3c2dee0dbd7e7d3c0e0dfd6d3d5d8898dedeff4f5f3f3f5f2f2eeede7f1f2f4f7f2f1f3f2f1f4f4d7ebf1f2f0eff1eff1fbbf8effeff4f543009bfb531f06050202080040e7f3e3482d62a35e318c99989b5701020301081f4eddf9f1f2f9f1d9d1d4e4f6faf2f3f5f3f3f0edf0ffde83b4d5d9d4c9c2c6b4d2d5d8e2e4e6ecefe9f2f4f3f3f2f1f2f9cdc5fbf1f4f4f3f5f6f2f4f2f2f5dce0f6f2f4f0f1f3f2fe9ba0ffedf7d61a00b1f6502100488c1000060062f7e94533bbf7ed8d81928893700b0001094858414ec2eff9d2a1a5aaa49ca6d3f8f5edeceff6fff5a64ba0e6e9dbe2e4d3d4c6d1bfc7d6d7dbe0eee7f0f3f3f4f2f4f4f7dca2f4f2f3f4f0f1f6f0f3f3f1f4e2daf9f5f4f1f5f4f0fb90a7d5f2fea8000cbef34d110094ffb83c00010070e84747e9f6f4e9637d8487984e02001365425f3e50b9caa1e3f6f9f5ebcca29fe8fefdfce8a0451c82cfc7b2c4d7d3cfe9d1aae6e5e9dfe1dfe2dcdce7f3f4f2f2f3f3f4a4ddf7f2f2f3f0f3f2f4f5f2f4ebd5f2f3f4f3f3f1f0fa8c5fbff5fb690010c4f646001dd7f7f6ec952b0000584043e2f5eef63f459169767f060305067395a184997be1f9eff0eff5faf7a662b5a3712a2869b1d0dfd9c7b5bcc3b0a9b7a3cad4f1eae3f5f5f7f4f4f4f3f1f5f4edf4b0c4fbf2f3f4f1f1f3ecf1f3f3edd5f3f1f0f4f3f3f3f7bf8fecf7e0230010c4f6470064fff2f0f2fee39135022344e6faf8ee2b14907c62923a02090064ab999c816ae9f0eff3d393a9e6fe64000b1540b1dac7c1d2dbd6dfdedaceccc7abafb9c4d0d0d2d7dae0e2f2f5f1f5f6f0eeb7bff8f0f0f4f1f3f1dcf3f3f5eec9f5f3f2f2f3f3f5f1f8fcf1fc9d00020fc4f23b00bfffeef3f5f3f6fdeda5343aafd6c6ba841b339d767a860d04020394848f9875acf5f9fccb93c2f4ff642d6991ccd7cdcac8c3c0c5bfcfdeded6dec9cfeae5e4eaece9e8dfdef1f6f4f2f3f1c4b8cef8f2f3f3edffb0bafdf0f3efbae4f5f6f4f0f1f3f2f1eef4ea3700010fcbed2538f4f4f5f1f2f2f0eef9ef433a89938e8c9c810e3783317331000c0039a26db2a479abb8b9dadef4d37d50d6d9d2dbd4c6bbc2c0d0cdd3cec8e1d1d1c8cbeae8edf1f6f7f5f3f4f2f3f6f1f2efbcbec6f9f1f3f0f5e73ab8fef3f2ebb3b8ecf6f1f1f3f1f5f4ecfe970005000ecde01896fff0f3f3f3f1f1f4f3e446358c9892968c9782162b3a477f10192102a29d8bcdc6c3b6bed3d5d98f93c7ccc9d2dad3d1d9e1d3d8dad4c2c8d6cdd6e7bcc9edeef3f4f3f2f1f1f0f2f7f1f5f0b4d7adf5f0f1f5fe6a0bd4f7f1f4eea9a6e8f6f2f0f4f3f5f1f2e2240003000acac136e6f7f0f3f3f5f3f4f1f6e74820399a747a9d979a780c1e1581460034063acf86adcbd0d0cdcbc7e4aec8ded3d5d0cac2c2c6cfcacacfdcd8dce8e7e5edcca6eaf2f4f2f0f0f3f3f1eff1f3f3eaafefa1e5fff1e776001adbfaf1f0f6c2c1f4f1f2f5f2f1f1edff7b0004010003c2997effeff1f4f3f4f2f3f4f7e5442603448839446a93a05f35232a720b11350c7fc388c1c1cbc1bcb6c4b0b1ccbbcad6d6dbdfd9d1d9c9d1d1d2d5d7dbe1edcfa8ecf4f0f0f0f1f2f4f3f3f4f4f5eb9ff0b6a3a7f19000011fdff6f3f2f5f6f4f2efeef4f1f1eff9c00e0002010100b079befff2f2f4f3f6f4f1f5f6e646250603431700092d517a3f69243c5b003d3537c8a07dc4bfcbc7c3bbc0afbdb3b2bebfcbd0c3d4d4dce5e5eaeadedee0ebe2e0f1edf1f2f2f3f3f4f4f4f4f4f5ec82e8e23a42e47c000025e7f6f5f0f4f1f4f4f3f4f0f0f0f2ee3c0005010001008581eef4f2f0f2f3f1f1f1f4f8e8472b162a39225b0700012a261776182919075f217ecb9997cdc2b2bbaccfcab1ccd6d6bdcac8d1ccd8d5d4dfe2e8ecefefececeff1f0f5f5f4f5f6f3f4f4f3f3f0f977bbac5865d67d000032eef5f4f1f4eff3f4f3f3f3f4efff850005010001010044bef9f0f7f3f2f3f1f3f2f2f6e7473dc6de4223a1520007010300384d000600213e25b0c781bfd8d6cfcad5c1a6cdccdad8cbdbd0ccd5cdd4d7dce7f2f2ecedf0eff2f2f2f3f3f3f3f2f6f2f0f0f9e7676565685dc17d000044f3f3f1f2f3f1f1f3f2f2f3f2fbc910010301000204004ff8f2f1f3f2f4f5f3f2f3f2f7e74745f37900034ca53f000805060b1f08040600493c58d4916eb8c0d1d7dadec3b2ddcfd0d9dcdbd9dee1dfe1e0e5eceef2f3f4f2f2f2f2f5f4f3f3f5f3eef0ffb6606064788073c18b00004ef8f4f4f2f1f1f4f2f1f3f2f1f1460003010000360e0051faf2f1f1f4f3f3f2eff4f4f7e7475295020105005896210001000002020c2b071286519dcf9fbec2c5c0bad1d3a0d3e6dcd9e4ded7d7e1f0eff2f2f1eef2f6f3f0f1f4f2f5f6f5f3f0f0fbee8e456d787a8f9691adaa09004ff6f2f3f5f5f5f3f0f3f5f0fc920005010102005e2e003bf4f8f3f0f0f2f1f3f0f4f1f5e74632218a4e0008056b75165178420405002f480047a870b0c7a4e2dcd6e0d2c3bfa2d4c9d7e3e2edf0eceaf1f2f1eeeef0f2f2f0f1f0eff4f3eff9faf5d24c2d616d7e97959691a0d3260042f3f3f2f3f4f6f4f2f2eff8d41b0003010004005d800023dbf9f3f4f2f2eff5f5f4f1f7e9461558ffde3b00010767c0f2fdef670004025a3c006fa282cd97c5e5d2d2d6dae0b4c2eedfdcd9eaf2eef3f2f0eef8f3ecededf3f7f9f4f7f6fdd46e4a3740656071928d9099a3bbcc560034eff5f4f5f4f2f3f4f0edf85d000401010003003fd92300bbfcf1f3f1f6f1f4f4f3f5f7e8453781b4f2e27d220033eff2ecf7d51702010a622500607c9bc8b1d7d8e1e3d5d5d4a8d2f6f3f3ededf3f4f3eeedb0c6f1f1edcdc8cdcfdfebab2a2c3c5b6b65729bb8b9a69a9ac5e9a50425e8f5f2f5f3f2f2efe9fda803020101000101001fe5970089fef0f5f2f2f2f2f4f3f3f2e64647d7bae8f0ffd0133ff5edebf3e53000060115480b002c53c3bac5b8edefecf0f2dfa7def7f0f1f1f4f1ecf6cb2539c4ecd15139353b45482a46706e6963687883d3fae0aea2b1edc12524eaf7f0f3f1f6f6eff5de2a00040000000101000fc7f83641faf3f4f4f3f3f5f4f1f0fdec4641e8feeeefe9fe7602c1fff8ffae8b1d000600172f01181e61c9c4b6ccf1eaeeecf2e1a6d9f7f2f5f4f2efff984367a9cbb9975a63635b5b646870888968537a81b3e8f3c8acb3e3e3603af4f3f3f1f2f0f0eefa6500070100010101010200a6ffbb24d1f5f0f3f3f5f1f2fbf5cd7f322a58c7f6edf1efe5581e9ec1a066320c0001030126140e6a3675d2d2aff1edebeaeef2cfa2e6f2f2f2f0f2ff80326a97c9a1ae697d78848a858e95a29f8a49618c92bed8b3b1b0c9e47a7afdf0f5f7f6f5eefaa804080103010000010103007bfef8839ffef0f4eeeffcfbc77f577540260022c5faf3f6fcf4740003054842050003030400211424a63f5df0b9d8f5f0f1f0eaadb2aef6f0f2f4f0fd7a397376c998bd9c9591a29ea9a499aaaba680709795b8bcaeb2b1c3dd8896fbf2f4f2f0edf4de1c36b62900030402010103004ef6f4e99ae0f1f5fff9bc573b91bcc7402408001a5d5460a8e0feae1d00032f2e090002020406190b40bf4e68c7c6fbf4f3e9f8aa8d80ddf6f1f1effe7c3a676ab698d2cf9c97a0a3a1a9a8a7a9aaa27e8e98bdbdafb2adc2e89c86f5f1f3eff1eaf65b03c0ffd656050000020305001ddaf4f2e6f5ffe3a75a4c6bc9d9d4c13d2605020100000003295463210004000e281800020201051c004ed4724898e2edf1eff0ed774de1f6f1f3f1ff8a378170a89da8f0c7a09ba1a2a7a7a7a6aeb1838ba6aeb1b9bbadc0e5ab7eebf3f2f0ecfea20074feeaf3f1a94f1e050000010098fff7e6b97c5d549ddae1d6d7dddd48250400020403040200000000010102000313030101020102090069ff9b2c78b1f6f1f0f5decbf5f1f1f3f0fdb0257180a6a48dd2e1ae9e9fa3a8a9aaaab2aa9f8fabafb1b4b9bac8e8d68be1f5f1eff4dd2300a9f8edeef1f8f4d9b28c6f5c3d2a464c625473c6d9e4dccce0eaece7472403000101000001020403010000000203000101000102020001058fffbe485ef5f3f1f3f5f9f2f2f3f3f3f8d31e456c8db58fbbbdb7a5a9a7a7a8acb2b5b9b290a7b4b4beb8b4cae0b89eccf6f1f2fa650053def5f2f0f2eff1fbfffdd48b4e416181c8d3e4d2c9d9d2e1f0ebf0e046230300010100010001020201000101000101000000000d423b1f00018cffd65d93fbf3efeff1f6f4f4f2f3f3ed381b3a7eba89c6aca5a7a7a9acb1b2b1b4b3af9eb9bbb0b5c0bbcfdec8b5b1f9e7f5b40240a1f4efeef2fafcefc38049386c8bcfdce3cfd7c5add4eeeaefecf0f0e1462303000101010002020000020100010100000101000105164d8b83430d82f9e87286f4f6f0eff1f3f2f2f1f1ff7921764eb287b4a996b3b1b2b0afb9b8bcbfb6b7bfbeb9bdbcb8cbaad6d8a8f3edf13d148fa6f3f1fde9b9783f236da3cee4e5eed3cbc4b6b8d0f1eceeece9eaecdf452303000101000402062a1f00030100010101010101010100000647979f648ce2f48e7eedf8f2f3f3f4f2f1f5fabd57feafa786b7b293bbb5b8b1b3bebab7c5c4babec0bdbec4c5c398d0eaafe8ff9700598dcfffe1833e407aaacaf6f4f0efedc598b5afd9eaf1ececeeedececeddf45230300010101010c9be8dd6b000201010101010100000101020100013683989dcef9a476dcf9f2f2f5f3f3f2f1fb7a8ee5c35b92dba3a2a8bfc0babdc2c4c7c6c3c6c2c4c0c1c7cce5ffd6a0f6ea2d108c98da924672bee8fef8f4ecf2efc6988dbed0eef3eceaecedebebedecefe1442303000101030066fff1fadd26000201010101010101000101010302000019506cb5ffca7bcafaf1f5f3f2f2f2f4ef6793ffb839dc978fa8b0c8decfccccc3c7c6c6c6c4cccad3a085a572bfff95006385979473d3fef6edecebeaf7e1a57d9fe4eceeeceaedededeaededeeeef0e144230400000003007ffde9eff44900050102030100010101010101010102030000082367b7c891cefbf3f0eff4f4f0f4ec6c81ccc6f2a6497ab7c1d6eddfc9c5c6cbccc4ccd0df9d50929dcdf9e72c1f9c5850a5f8f7eceff0eeeff2d3919dc4edeeececebebefedecedeeececebf1e044230601000002002fddfbfec39b4100020000000101000101010100000100010400123c3e455244a7f0fefefbf4f2eef4f79060bbf3ffbe4b5ea2c1c4c7c2c5c1c9d4d3d9d0835bd9fffaf1fa990075aa5376f6ecebeeeceaf3ecad82b2ddeeeeeceeefeaecebecebedeeedebecf2e245230303000101020040b380104ee24b325f5a0b00010001010101010101010001010b85bc884f45233d6a97c2e5f9fffdf7fdca736ca4ecf08449709cb8c6d2cfc9bb9d754a77e8f9ececf4e4211899815adff2edeef1ebf2dea894c5ecefe9ecf0ebe9eff2eeeeecebedefe8eaeee14736280002010001001356250002acf06f909202030101010101010101010101000300389e91a2a78766443b32345484aed5effcffd7815f8ec2a0593f394f5c5b513f597fbdfef2efeef3fc5e08889d78b2f4eeeff0eeedd0bad8e9edeeedeeebeeedeee8e2eee9e6e7e5e8e4e7ebdd4430671c0003000200136b5d25003befdf7d300104010001010101010101010001010029a9957f8ca8b0a796806c71564b383b5781b8e1d1a9877a7a7048495b8a9792e3f9d5cce9f0f3e25b0480a18395e8f0ecedecf1e1c8ecebe9edebeaebedeceaeceae8eceae8e5e3e3e4e4e9d74340756909010102040066835a13009ef4db8c5102020100010101010101000101000007a2d1a0807d8fa4a4a99ca3bcc4a89a7c4632274d658ba7c2ddf4fcfffeffe7c4eee0beb0bfcf35057db18f97dbefededebeaeeecefedeaeeeff0ece8ebedeaebebe9ebeae9e6e5e8e4e4e9d84549c28b6f00060202001aa16d610043a6d3e0c9450003030001010101010001000003006ae2dccea0948691afa297a6a8b0cfbeada9ab8f695235373a53666e8ba6b2a9eff0f3e3ec710c98aaafa6e1f5ebedebeae6ebede7ecebedeeece5ebede8e9eaebe1e2e6e2e5e3e5e3e5e8da4733bea8a646000400030085937749008fa1e5fe99461a0002000101010100010000040062dcdaf8ebcf997c83a99485b4b8a7a3a2a4c5b7c2afacae9e8d80624e45491b80ffeef7ec2b6fb7b1c6ddf2eceeefeceeecebeeeceeeeecefe9e5edeae2e5e8e8e7e4e2e5e7e4e0e5e7e9dd4645b0d089b319000304004cc54b89154aafb3dbc77c890d00030101010101000100030040d6e4f2f3f6f4d3a27b626ebbb2b5b5afa7bca9a799b0bdb7b6abacac868c803d7ae8f3586df3d9ededf2eeeeedeff2edeeeeeeefeee9e7eeecebe9e4e5e8e6e3e6e7e3e7e6e5e3e4e5e8d84239b6c4aa91960003030018c98946800295a2aa9ec3889b0d00020001000100010003002ccfe0f0f0f0f2f7eec5986b6c96ada9a7a8a8b2c5b7ac8f92877f84939dafe7e66b4f475eeeeeedededebedefecebebececececededebe9e9e7e3e2e8e5e6e3e3e4e6e4e3e4e4e6e5e3e8db423fb4bfc569ac630006040096e24a8a4c22bba1a6b3bb9aa2050202000100000100020012a7ecf2f4f1f1f1f0f7f7c587909da8b597b3b689647594aec5dbecf4f8f9f4f5f7c7bdf2f1ebeeefe8ecefebedeeedecf1eeeceaefeae8e6e6e7e4e3e4e3e2e6e2e5e6e6e3e4e3e3e7e7c03b3dadc0bf9871c7290006003df08d6d9b3684a4b391d795ac970005020001010001010008a8e9f1f4f8f1f0efeff0f3f2e2d8c6b1bc704e70b1e6f7fdfdf7f2f0eff2f4f2eff5f7eceeececedecebedebeceff0eceeeeebedeaebebecedeae6e8e6e9e6e1e7e7e5e7e3e8e6e4e4ccb5414ac1bac2aa66a7990403020391e073ae5e6baa99bb8de972d16800060201000100010102a7fdeff0d8eff3f0f3f1f1f0f0f0fab95549c1fbfcf6f0f0f2f2f2f2f3f3f4f3f3e9edf1efebecedf1efecefeef1eeeaeaeef0ecebefeae7e5e3e5e5e4e4e7e5e4e7e5e5e4e2e7e4d0c5b53a48e6c2bac57992bd5a00050872d1a0ab7768b2a0a6aca3ce6ad322000400010100020015bcf9ecf6b8d7f5f1f1f3f2efeffeab4a7ae5fff1f1f3f1f3f3f5f5f5f3f2efefefedefeeeeeef0ecedf1eceef0efeef0efececedece6e4e8e8e6e5e2e7e5e6e7e7e5e4e6e8e3e4ddc8c5b83b3bd8e7b8c39989c9a62200007fc5b57bcc5fdaa3a0b999c5a08fad000202010001020021c5f4f0f8cab5fbf0f3f4eff5fd8548bff7f5f1f3f2f0f4f6f2f5f4f3f2f2f0f0f0eeecefeef0f0eff0f0eeedeeeeebebeeecf0ecf0e9e2e2e5e6e4e7e4e4e6e4e6e6e4e4e3e5ead1bdc3b53d2f7df3d2babe89d4bb61000028d0af8ac2789bcf9e99c58adf76c5700005010001030031ecf4f2f7e2a4e2f1f1edf7f96852deeff3f2f0f0f2f6f5f6f2f4f1f2f2f2f2f0f0f2eceff0eeeef0f0eff1f0eceeedeaeaf1d29cb2eee7e5e5e7e4e7e6e1e5e5e4e5e4e1e8e3e1bfc5c4ad374f9fa5f9c0c5928ce78f27010b91d484b18a4fe0aca6a2c398d677dc3c0003010003004cf5f3f1eff7a67bc7f6faeb5a66e8f4f2f2f3f3f0f4f4f4f3f1f1eaedf2f2eeeeefeeefededeeefeeeae7ecedeaecefebebf0bddaa8bbefe5e2e4e3e5e6e7e5e6e4e2e7e5dfddb8bcbbbbad3e3de38ec6efbcaa4fc3dc4a000f88c1b8ada475acdaa3a2b8a5b5b3b2c107010300030078feeff3edf3d873bdffe34a77dee8f4f2f3f3f4f2f1f1f2f3f0efefeeefefecf0eeebeeedecececebedededededeeedeeeceeccbfeba4d5ece4e4e3e5e6e4e0e7e9e6e0dacfb4bdb6b6bcb4392ea9df7ce7dbbf8b99deaf090099bcc5a9ab8ecdb2c9a69cd08dd69bdf780005020200affcecf2f1eff0e3fbd5418cdcdcf3f2f4f1eff5f2f1f3f1f3eef3f5f5f0e8ede9eceeededecebededefefeceaeaedebebeeefeba4bde3a3d5eae3e3e1e2e8e4e4dde6c4c9bab9b7bbbfc6ae3e4ba4d8bd8cf6edb293b3f17f0052e8adb394aaddb5cbb2a7a2cc98bc97e8340005002ae8f9f2f6f7f3f2fed2449de2defbf7f6f8f8f7f8f7f5f7f4f6f6efeddbc1cbbedef4f3f2f2f2f1f3f2f0f1f0edeef0f0eff0edf4eaa2c7dea6dbece5e5e8dbd1c6bdc4c4bdbdbbbfbcc9c1b03a4ad8a1de88abf29c75acaed52511aac597a6b0c3cd9cc5989eaba19a80b9ab0807006eefe3e5e3e4e3eac7609fdfcee9e8e7e7e6e5e6e7e7e6e6e2e4e5b8a58398c2d0e2e2e1e2e1e0e0e1e1e0dddedee0e1e1e1e0e0dde3db86c6ce8dcad9c4caafb6aab5b0b2b5b0b8acb7b2bcaf432c4b40404035493a3540394531283544383b3941413e3f3b403744373a3645292525394443444345444936304c44464446484746454546454646454442393a333e4849424244464546444646444344454545444443434542473d374a393c4440423f3e413e40414440403f3f4043422c"
local function unhex(s)
    return (s:gsub("..",function(h) return string.char(tonumber(h,16)) end))
end
local function drawPixelPhoto(target,hex,w,h,channels)
    local pixels=create("Frame",{Name="PhotoPixels",Size=UDim2.fromScale(1,1),
        BackgroundTransparency=1,BorderSizePixel=0,ZIndex=1},target)
    local bytes=unhex(hex)
    local previous={}
    for y=0,h-1 do
        local x=0
        local current={}
        while x<w do
            local i=(y*w+x)*channels+1
            local sample=bytes:sub(i,i+channels-1)
            local rr,gg,bb=sample:byte(1,3)
            if channels==1 then gg,bb=rr,rr end
            local run=1
            while x+run<w do
                local j=i+run*channels
                if bytes:sub(j,j+channels-1)~=sample then break end
                run+=1
            end
            local key=x..":"..run..":"..sample
            local entry=previous[key]
            if entry then
                entry.rows+=1
                entry.node.Size=UDim2.fromScale(run/w,entry.rows/h)
            else
                local node=create("Frame",{BorderSizePixel=0,BackgroundColor3=Color3.fromRGB(rr,gg,bb),
                    Position=UDim2.fromScale(x/w,y/h),Size=UDim2.fromScale(run/w,1/h)},pixels)
                entry={node=node,rows=1}
            end
            current[key]=entry
            x+=run
        end
        previous=current
    end
    return pixels
end
-- Alternativa nativa de Roblox: cria a imagem com dados incorporados.
-- Se a experiência não permitir EditableImage, o carregador normal continua.
local function mountNativePhoto(target,raw,w,h,scale,radius)
    if not alive or not target.Parent then return false end
    local editable,visual
    local ok=pcall(function()
        if not buffer or not Content then error("imagem nativa indisponível") end
        local assetService=game:GetService("AssetService")
        editable=assetService:CreateEditableImage({Size=Vector2.new(w,h)})
        if not editable then error("sem orçamento de imagem") end
        local bytes=unhex(raw)
        assert(#bytes==w*h,"dados da imagem inválidos")
        local rgba=buffer.create(w*h*4)
        for i=1,#bytes do
            local g=bytes:byte(i)
            local j=(i-1)*4
            buffer.writeu8(rgba,j,g)
            buffer.writeu8(rgba,j+1,g)
            buffer.writeu8(rgba,j+2,g)
            buffer.writeu8(rgba,j+3,255)
        end
        editable:WritePixelsBuffer(Vector2.new(0,0),Vector2.new(w,h),rgba)
        visual=create("ImageLabel",{Name="NativeWallpaper",Size=UDim2.fromScale(1,1),
            BackgroundTransparency=1,BorderSizePixel=0,ScaleType=scale,ZIndex=2},target)
        visual.ImageContent=Content.fromObject(editable)
        round(visual,radius)
    end)
    if not ok or not alive or not target.Parent then
        if visual then pcall(function() visual:Destroy() end) end
        if editable then pcall(function() editable:Destroy() end) end
        return false
    end
    visual.Destroying:Connect(function()
        pcall(function() editable:Destroy() end)
    end)
    return visual
end

local function mountPhoto(target,filename,png,raw,w,h,channels,scale,radius,nativeRaw,nativeW,nativeH)
    local fallback
    local finished=false
    local triedNative=false
    local function showFallback()
        if finished or not alive or not target.Parent or fallback then return end
        if nativeRaw and not triedNative then
            triedNative=true
            local native=mountNativePhoto(target,nativeRaw,nativeW,nativeH,scale,radius)
            if native then
                if finished then native:Destroy(); return end
                finished=true
                if fallback then fallback:Destroy(); fallback=nil end
                return
            end
        end
        if not finished then fallback=drawPixelPhoto(target,raw,w,h,channels) end
    end
    -- A alternativa surge mesmo se uma API externa ficar bloqueada.
    task.delay(1.5,showFallback)
    task.spawn(function()
        local loaders={}
        if type(getcustomasset)=="function" then table.insert(loaders,getcustomasset) end
        if type(getsynasset)=="function" and getsynasset~=getcustomasset then table.insert(loaders,getsynasset) end
        if #loaders==0 or type(writefile)~="function" then showFallback(); return end
        local written=pcall(function() writefile(filename,unhex(png)) end)
        if not written then showFallback(); return end
        for _,loader in ipairs(loaders) do
            if finished or not alive or not target.Parent then return end
            local ok,asset=pcall(loader,filename)
            if finished or not alive or not target.Parent then return end
            if ok and type(asset)=="string" and asset~="" then
                local made,img=pcall(function()
                    local o=create("ImageLabel",{Name="EmbeddedPhoto",Size=UDim2.fromScale(1,1),
                        BackgroundTransparency=1,Image=asset,ImageTransparency=0,ScaleType=scale,
                        BorderSizePixel=0,ZIndex=2},target)
                    round(o,radius)
                    return o
                end)
                if made and img then
                    for attempt=1,25 do
                        if finished then img:Destroy(); return end
                        if not alive or not target.Parent then return end
                        local loaded,value=pcall(function() return img.IsLoaded end)
                        if loaded and value then
                            finished=true
                            img.ImageTransparency=0
                            if fallback then fallback:Destroy(); fallback=nil end
                            return
                        end
                        task.wait(0.15)
                    end
                    img:Destroy()
                end
            end
        end
        showFallback()
    end)
end
mountPhoto(iconBox,"catghosting_header_80296.png",photoPNG,photoRGB,22,30,3,Enum.ScaleType.Fit,8)
mountPhoto(backdrop,"catghosting_background_80319.png",backgroundPNG,backgroundGray,44,44,1,Enum.ScaleType.Crop,14,backgroundNative,112,112)

create("TextLabel",{
    Size=UDim2.new(1,-143,0,59),Position=UDim2.fromOffset(56,1),
    BackgroundTransparency=1,TextColor3=white,Text="cat ghosting-hub",
    Font=titleFont,TextSize=18,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,
    TextStrokeColor3=Color3.fromRGB(16,10,18),TextStrokeTransparency=0.4,ZIndex=2
},foreground)
local mini=button(foreground,"−",UDim2.fromOffset(32,34),UDim2.new(1,-76,0,14))
local hide=button(foreground,"×",UDim2.fromOffset(32,34),UDim2.new(1,-38,0,14))
mini.ZIndex=2
hide.ZIndex=2
local open=button(gui,"cat",UDim2.fromOffset(55,44),UDim2.new(1,-65,0.5,0))
open.Font=titleFont
open.TextColor3=pink
open.Visible=false
local status=create("TextLabel",{
    Position=UDim2.fromOffset(10,62),Size=UDim2.new(1,-20,0,45),
    BackgroundColor3=surface,BackgroundTransparency=0.38,TextColor3=muted,TextSize=12,TextWrapped=true,
    Font=bodyFont,Text="Pronto. Carregando catálogo."
},foreground)
round(status,8)
local scroll=create("ScrollingFrame",{
    Position=UDim2.fromOffset(10,114),Size=UDim2.new(1,-20,1,-124),
    BackgroundTransparency=1,BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,
    CanvasSize=UDim2.new(),ScrollBarThickness=4,ScrollBarImageColor3=pink
},foreground)
local function layout(parent,padding)
    return create("UIListLayout",{Padding=UDim.new(0,padding or 6),
        SortOrder=Enum.SortOrder.LayoutOrder},parent)
end
layout(scroll,8)
local collapsed=false
mini.Activated:Connect(function()
    collapsed=not collapsed
    status.Visible=not collapsed
    scroll.Visible=not collapsed
    panel.Size=collapsed and UDim2.new(0.87,0,0,63) or UDim2.new(0.87,0,0.88,0)
    mini.Text=collapsed and "+" or "−"
end)
hide.Activated:Connect(function() panel.Visible=false; open.Visible=true end)
open.Activated:Connect(function() panel.Visible=true; open.Visible=false end)
local function say(t) if alive then status.Text=tostring(t) end end
local order=0
local currentParent=scroll
local redraw={}
local function refresh()
    for _,f in ipairs(redraw) do f() end
end
local function row(t,parent,height)
    order+=1
    local b=button(parent or currentParent,t,UDim2.new(1,0,0,height or 38))
    b.LayoutOrder=order
    return b
end
local function textRow(t,parent,height)
    order+=1
    local label=create("TextLabel",{Size=UDim2.new(1,0,0,height or 36),
        LayoutOrder=order,BackgroundColor3=surface,BackgroundTransparency=0.38,TextColor3=muted,
        TextStrokeColor3=Color3.fromRGB(0,0,0),TextStrokeTransparency=0.45,
        Font=bodyFont,TextSize=12,TextWrapped=true,Text=t,TextXAlignment=Enum.TextXAlignment.Center
    },parent or currentParent)
    round(label,7)
    return label
end
local function inputRow(placeholder,parent)
    order+=1
    local b=create("TextBox",{Size=UDim2.new(1,0,0,38),LayoutOrder=order,
        BackgroundColor3=dark,BackgroundTransparency=0.34,TextColor3=white,PlaceholderColor3=muted,Text="",
        PlaceholderText=placeholder,TextSize=13,Font=bodyFont,ClearTextOnFocus=false,
        BorderSizePixel=0
    },parent or currentParent)
    round(b)
    return b
end
local function section(t,parent,expanded,suffix)
    order+=1
    local card=create("Frame",{LayoutOrder=order,Size=UDim2.new(1,parent and 0 or -6,0,42),
        BackgroundColor3=surface,BackgroundTransparency=0.92,BorderSizePixel=0},parent or scroll)
    round(card,10)
    local head=button(card,"",UDim2.new(1,0,0,42))
    head.BackgroundColor3=headerColor
    head.BackgroundTransparency=0.44
    head.Font=Enum.Font.GothamBold
    head.TextSize=13
    local body=create("Frame",{Position=UDim2.fromOffset(7,49),
        Size=UDim2.new(1,-14,0,0),BackgroundTransparency=1},card)
    local bodyLayout=layout(body,6)
    local isOpen=expanded==true
    local function draw()
        local h=bodyLayout.AbsoluteContentSize.Y
        head.Text=(isOpen and "−  " or "+  ")..t..(suffix and suffix() or "")
        body.Visible=isOpen
        body.Size=UDim2.new(1,-14,0,h)
        card.Size=UDim2.new(1,parent and 0 or -6,0,isOpen and (56+h) or 42)
    end
    head.Activated:Connect(function() isOpen=not isOpen; draw() end)
    bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(draw)
    table.insert(redraw,draw)
    draw()
    if not parent then currentParent=body end
    return body
end
local function running(key)
    return function() return active[key] and "  • ON" or "" end
end
local function toggle(t,key,guard)
    local b=row("")
    local function draw()
        b.Text=t.."  |  "..(active[key] and "ON" or "OFF")
        b.BackgroundColor3=active[key] and green or dark
    end
    table.insert(redraw,draw)
    b.Activated:Connect(function()
        if active[key] then
            if key=="release" then pauseRelease() else active[key]=false end
        elseif not guard or guard() then
            active[key]=true
            if key=="release" then releaseRevision+=1 end
        end
        refresh()
    end)
    draw()
end
local function choose(t,table_,isRarity)
    local b=row("")
    local function draw()
        b.Text=(table_[t] and "✓  " or "○  ")..t
        if not isRarity and not seedIDs[t] then b.Text=b.Text.." (ID pendente)" end
        b.BackgroundColor3=table_[t] and green or dark
    end
    table.insert(redraw,draw)
    b.Activated:Connect(function()
        table_[t]=not table_[t]
        if isRarity then
            local wasActive=active.release
            pauseRelease()
            if wasActive then say("Confirme novamente a libertação.") end
        end
        refresh()
    end)
    draw()
end

local function safeRequire(name)
    local m=RS:FindFirstChild(name)
    if not m or not m:IsA("ModuleScript") then return end
    local ok,t=pcall(require,m)
    if ok and type(t)=="table" then return t end
end
local eggButton
local catalogBusy=false
local function loadCatalogs()
    if catalogBusy then return end
    catalogBusy=true
    say("Lendo GameConfig...")
    local cfg=safeRequire("GameConfig")
    if not cfg then
        catalogBusy=false
        say("GameConfig indisponível.")
        return
    end
    if not alive then catalogBusy=false; return end
    if active.release then pauseRelease() end
    loadPassiveCatalog(cfg)
    local nextSeeds,nextEggs={},{}
    spiritRarities={}
    if type(cfg.SeedsById)=="table" then
        for _,entry in pairs(cfg.SeedsById) do
            if type(entry)=="table" and type(entry.id)=="string" then
                for _,label in ipairs(seedNames) do
                    if entry.name==label then nextSeeds[label]=entry.id end
                end
            end
        end
    end
    seedIDs=nextSeeds
    if type(cfg.SpiritsByRarity)=="table" then
        for group,entries in pairs(cfg.SpiritsByRarity) do
            local groupRarity=rarity(group)
            if type(entries)=="table" then
                for _,entry in pairs(entries) do
                    if type(entry)=="table" and type(entry.id)=="string" then
                        local entryRarity=rarity(entry.rarity)
                        if groupRarity and entryRarity and groupRarity~=entryRarity then
                            spiritRarities[entry.id]=false
                        else
                            rememberRarity(entry.id,entryRarity or groupRarity)
                        end
                    end
                end
            end
        end
    end
    local previous=eggs[eggIndex] and eggs[eggIndex].id
    if type(cfg.EggsById)=="table" then
        for _,entry in pairs(cfg.EggsById) do
            if type(entry)=="table" and type(entry.id)=="string" and type(entry.name)=="string" then
                table.insert(nextEggs,{id=entry.id,name=entry.name,price=tonumber(entry.price) or math.huge})
            end
        end
    end
    if #nextEggs>0 then
        table.sort(nextEggs,function(a,b)
            if a.price==b.price then return a.name<b.name end
            return a.price<b.price
        end)
        eggs=nextEggs
        eggIndex=1
        for i,e in ipairs(eggs) do if e.id==previous then eggIndex=i; break end end
        if eggButton then eggButton.Text="Ovo: "..eggs[eggIndex].name.." >" end
        if previous and eggs[eggIndex].id~=previous then active.egg=false end
    end
    for name,v in pairs(pickedSeeds) do if v and not seedIDs[name] then active.seed=false end end
    catalogBusy=false
    refresh()
    say("Catálogo: "..count(seedIDs).."/3 sementes; "..count(spiritRarities).." espíritos; "..#eggs.." ovos.")
end
section("CATÁLOGO",nil,false)
row("Atualizar catálogo").Activated:Connect(function() task.spawn(loadCatalogs) end)

section("OVOS",nil,true,running("egg"))
eggButton=row("Ovo: Ovo Celestial >")
eggButton.Activated:Connect(function()
    eggIndex=eggIndex%#eggs+1
    eggButton.Text="Ovo: "..eggs[eggIndex].name.." >"
end)
local eggInput=inputRow("Outro ID de ovo (se confirmado)")
row("Adicionar ID de ovo").Activated:Connect(function()
    local id=eggInput.Text
    if #id==0 or #id>80 or not id:match("^[%w_%-]+$") then say("Informe um ID válido."); return end
    for i,e in ipairs(eggs) do
        if e.id==id then eggIndex=i; eggButton.Text="Ovo: "..e.name.." >"; return end
    end
    table.insert(eggs,{id=id,name=id})
    eggIndex=#eggs
    eggButton.Text="Ovo: "..id.." >"
end)
toggle("Chocar ovos","egg")

section("LIBERTAR ESPÍRITOS",nil,false,running("release"))
for _,r in ipairs(rarities) do choose(r,pickedRarities,true) end
toggle("Libertação automática","release",function()
    if not selected(pickedRarities) then say("Selecione raridades."); return false end
    if os.clock()>confirmUntil then
        confirmUntil=os.clock()+8
        say("Aperte novamente para confirmar.")
        return false
    end
    confirmUntil=0
    return true
end)

local protectBody=section("PRESERVAR ARCO-ÍRIS",nil,false,function()
    local n=count(keepRainbow)
    return n>0 and ("  • "..n) or ""
end)
textRow("ON: preserva Arco-íris somente desta raridade.\nOFF: segue a regra de libertação normal.",protectBody,58)
for _,r in ipairs(rarities) do
    local b=row("",protectBody)
    local function draw()
        local on=keepRainbow[r]==true
        b.Text=r.."  |  "..(on and "ON" or "OFF")
        b.BackgroundColor3=on and green or dark
    end
    b.Activated:Connect(function()
        local wasActive=active.release
        keepRainbow[r]=not keepRainbow[r]
        pauseRelease()
        refresh()
        say(r..": Arco-íris "..(keepRainbow[r] and "protegido" or "sem proteção")..(wasActive and ". Confirme novamente a libertação." or "."))
    end)
    table.insert(redraw,draw)
    draw()
end
local scanReport=textRow("Confira se o inventário permite identificar Arco-íris.",protectBody,43)
local scanBusy=false
row("Verificar Arco-íris no inventário",protectBody).Activated:Connect(function()
    if scanBusy then return end
    scanBusy=true
    task.spawn(function()
        local out,err=request(dojo,"state")
        scanBusy=false
        if not alive then return end
        local st=stateFrom(out)
        if not st then say(err or "Inventário indisponível."); return end
        -- Primeira leitura: reconhece Rainbow mesmo se aparecer no final do inventário.
        for _,s in pairs(st.spirits) do
            if type(s)=="table" then readRainbow(s) end
        end
        local yes,no,unknown=0,0,0
        for _,s in pairs(st.spirits) do
            if type(s)=="table" then
                local result=readRainbow(s)
                if result==true then yes+=1
                elseif result==false then no+=1
                else unknown+=1 end
            end
        end
        scanReport.Text="Arco-íris: "..yes.."  |  Sem Arco-íris: "..no.."\nNão identificados: "..unknown
        say(unknown>0 and "Espíritos sem identificação são preservados nas raridades protegidas." or "Leitura de Arco-íris concluída.")
    end)
end)

section("DOJO",nil,false,running("dojo"))
toggle("Coletar energia","dojo")

section("CASA DE CHÁ",nil,false,running("seed"))
for _,s in ipairs(seedNames) do choose(s,pickedSeeds,false) end
toggle("Comprar sementes","seed",function()
    for name,v in pairs(pickedSeeds) do
        if v and not seedIDs[name] then say("ID pendente: "..name); return false end
    end
    if not selected(pickedSeeds) then say("Selecione sementes."); return false end
    return true
end)

section("ANTI-AFK",nil,false,running("jump"))
toggle("Anti-AFK","jump")
textRow("Tentativa de atividade a cada 5 minutos.",nil,30)
currentParent=scroll
local stop=row("PARAR TUDO")
stop.Size=UDim2.new(1,-6,0,42)
stop.BackgroundColor3=Color3.fromRGB(135,54,87)
stop.Activated:Connect(function()
    pauseRelease()
    for k in pairs(active) do active[k]=false end
    refresh()
    say("Desativado.")
end)
local close=row("Encerrar painel")
close.Size=UDim2.new(1,-6,0,38)
close.Activated:Connect(function() gui:Destroy() end)
task.spawn(loadCatalogs)

local function usedInMachines(machines,uid)
    local hit=false
    walk(machines,function(t)
        for k,v in pairs(t) do if k==uid or v==uid then hit=true end end
    end)
    return hit
end
local function protected(s,machines)
    return s.eq or s.fav or s.helper or s.locked or s.lock or s.training or s.at or usedInMachines(machines,s.uid)
end
local function releaseStep()
    local revision=releaseRevision
    local out,err=request(dojo,"state")
    if not out then say(err); return end
    if not alive or not active.release or revision~=releaseRevision then return end
    local st=stateFrom(out)
    if not st or type(st.machines)~="table" then
        pauseRelease(); refresh(); say("Estado de treino não confirmado. Libertação bloqueada."); return
    end
    local uids={}
    local known,kept,uncertain=0,0,0
    -- Confirma a identidade de Arco-íris antes de aplicar a proteção.
    for _,s in pairs(st.spirits) do
        if type(s)=="table" then readRainbow(s) end
    end
    for _,s in pairs(st.spirits) do
        if type(s)=="table" and type(s.uid)=="string" and type(s.id)=="string" then
            local explicit=rarity(field(s,"rarity","Rarity","raridade","tier"))
            local catalog=spiritRarities[s.id]
            local r=explicit or (type(catalog)=="string" and catalog or nil)
            if catalog==false or (explicit and type(catalog)=="string" and explicit~=catalog) then r=nil end
            if r then known+=1 end
            if r and pickedRarities[r] and not protected(s,st.machines) then
                local keep,reason=passiveProtected(r,s)
                if keep then
                    kept+=1
                    if reason=="unknown" then uncertain+=1 end
                elseif #uids<5 then table.insert(uids,s.uid) end
            end
        end
    end
    if known==0 then
        pauseRelease(); refresh(); say("Raridades não confirmadas. Libertação bloqueada."); return
    end
    if #uids==0 then
        if uncertain>0 then
            say("Mantidos "..kept.." espíritos ("..uncertain.." sem passiva confirmada).")
        elseif kept>0 then say("Proteção Arco-íris: "..kept.." preservados.")
        else say("Nenhum espírito elegível para libertação.") end
        return
    end
    if not alive or not active.release or revision~=releaseRevision then return end
    local opResponse=request(spirit,"nextOp",nil)
    local op=getOp(opResponse)
    if not alive or not active.release or revision~=releaseRevision then return end
    if not op then pauseRelease(); refresh(); say("Operação não confirmada. Libertação bloqueada."); return end
    local result,e=request(spirit,"releaseMany",{op=op,uids=uids})
    if result then
        say("Libertação: "..#uids.." solicitados; "..kept.." preservados pela proteção Arco-íris.")
    else pauseRelease(); refresh(); say(e) end
end

local due={egg=0,release=0,dojo=0,seed=0}
local seedCursor=0
task.spawn(function()
    while alive do
        local now=os.clock()
        if active.egg and now>=due.egg then
            local ok,err=request(spirit,"buyEgg",eggs[eggIndex].id)
            due.egg=os.clock()+5
            if ok then say("Chocagem solicitada.") else active.egg=false; refresh(); say(err) end
        end
        if alive and active.release and os.clock()>=due.release then
            releaseStep(); due.release=os.clock()+8
        end
        if alive and active.dojo and os.clock()>=due.dojo then
            local ok,err=request(dojo,"collect",nil)
            due.dojo=os.clock()+15
            say(ok and "Coleta solicitada." or err)
        end
        if alive and active.seed and os.clock()>=due.seed then
            local picks={}
            for _,s in ipairs(seedNames) do if pickedSeeds[s] and seedIDs[s] then table.insert(picks,s) end end
            if #picks>0 then
                seedCursor=seedCursor%#picks+1
                local ok,err=request(buy,seedIDs[picks[seedCursor]],1)
                say(ok and ("Compra solicitada: "..picks[seedCursor]) or err)
            end
            due.seed=os.clock()+12
        end
        task.wait(0.5)
    end
end)
-- Tentativa de entrada pelo serviço VirtualUser, caso o cliente o permita.
-- Não desativa nem contorna checagens do Roblox; a aceitação como atividade
-- não é garantida. Se o serviço negar acesso, o painel informa a falha.
local virtualUser
pcall(function() virtualUser=game:GetService("VirtualUser") end)
local lastAttempt=-math.huge
local lastIdle=0
local busy=false
local unsupported=false
local function tryActivity()
    if not alive or not active.jump or busy or unsupported then return end
    if os.clock()-lastAttempt<25 then return end
    lastAttempt=os.clock()
    busy=true
    local ok,err=pcall(function()
        assert(virtualUser,"VirtualUser indisponível")
        virtualUser:CaptureController()
        local camera=workspace.CurrentCamera
        virtualUser:ClickButton2(Vector2.new(0,0),camera and camera.CFrame or CFrame.new())
    end)
    busy=false
    if not ok then
        unsupported=true
        active.jump=false
        if alive then refresh(); say("Anti-AFK não suportado neste cliente: "..tostring(err):sub(1,100)) end
    elseif alive then
        say("Anti-AFK: entrada solicitada; aguarde teste do temporizador.")
    end
end
local idleConnection=player.Idled:Connect(function(seconds)
    if not alive or not active.jump then return end
    lastIdle=seconds
    if seconds>=900 then say("Ainda inativo há 15 min ou mais; toque no jogo.") end
    task.spawn(tryActivity)
end)
gui.Destroying:Connect(function() idleConnection:Disconnect() end)
task.spawn(function()
    local nextAttempt
    while alive do
        if not active.jump then
            nextAttempt=nil
            unsupported=false
        elseif not nextAttempt then
            nextAttempt=os.clock()+300
            tryActivity()
        elseif os.clock()>=nextAttempt then
            nextAttempt=os.clock()+300
            tryActivity()
        end
        task.wait(0.5)
    end
end)
