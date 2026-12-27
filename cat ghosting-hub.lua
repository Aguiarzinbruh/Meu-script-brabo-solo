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
-- Proteções por raridade: jamais compartilham a mesma tabela.
local keepPassives={}
for _,r in ipairs(rarities) do keepPassives[r]={} end
local releaseRevision=0
local function pauseRelease()
    releaseRevision+=1
    active.release=false
    confirmUntil=0
end
local passiveOptions={rainbow="Arco-íris"}
local passiveAliases={}
local confirmedPassives={}
local passiveFieldOverride=""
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
local function canonicalPassive(v)
    local k=normalizePassive(v)
    if not k then return nil end
    if passiveAliases[k] then return passiveAliases[k] end
    if k=="arcoiris" or k=="rainbow" then return "rainbow" end
    if k=="" or k=="none" or k=="normal" or k=="nopassive" or k=="sempassiva" or k=="semtrait" then return "" end
    -- IDs numéricos exigem uma tradução explícita no catálogo.
    if type(v)=="number" or k:match("^%d+$") then return nil end
    return k
end
local function rememberPassive(v,confirmed)
    local k=canonicalPassive(v)
    if not k or k=="" then return k end
    if not passiveOptions[k] and count(passiveOptions)<40 then
        passiveOptions[k]=tostring(v):sub(1,64)
    end
    if confirmed then confirmedPassives[k]=true end
    return k
end
local function loadPassiveCatalog(cfg)
    -- Usa apenas catálogos declaradamente de passivas/traços.
    for _,name in ipairs({"PassivesById","Passives","SpiritPassivesById","SpiritPassives","TraitsById","Traits","MutationsById","Mutations"}) do
        local entries=cfg[name]
        if type(entries)=="table" then
            for id,entry in pairs(entries) do
                if type(entry)=="table" then
                    local label=field(entry,"name","Name","displayName","label")
                    local key=type(label)=="string" and rememberPassive(label,true) or nil
                    if key and key~="" then
                        local explicitId=field(entry,"id","Id","key")
                        if explicitId~=nil then
                            local aliasKey=normalizePassive(explicitId)
                            if aliasKey and aliasKey~="" then passiveAliases[aliasKey]=key end
                        end
                        if type(id)=="string" then
                            local aliasKey=normalizePassive(id)
                            if aliasKey and aliasKey~="" then passiveAliases[aliasKey]=key end
                        end
                    end
                elseif type(entry)=="string" then
                    local key=rememberPassive(entry,true)
                    if key and key~="" and type(id)=="string" then
                        passiveAliases[normalizePassive(id)]=key
                    end
                end
            end
        end
    end
end
local passiveFields={"passive","Passive","passives","Passives","passiveId","passiveID","passiveIds","passiveName","passiveKey",
    "passiva","passivas","trait","traits","Trait","Traits","traitId","traitIds","mutation","mutations","mutationId"}
local function readPassives(s)
    local keys={}
    local found=false
    local valid=true
    local function parse(v,depth)
        if depth>3 then return false end
        if v==false then return true end
        if type(v)=="string" or type(v)=="number" then
            local k=rememberPassive(v,true)
            if k==nil then return false end
            if k~="" then keys[k]=true end
            return true
        end
        if type(v)~="table" then return false end
        if next(v)==nil then return true end
        local name=field(v,"name","Name","displayName","label")
        if type(name)=="string" then return parse(name,depth+1) end
        local id=field(v,"id","Id","key","passiveId","traitId")
        if type(id)=="string" or type(id)=="number" then return parse(id,depth+1) end
        local all=true
        for k,value in pairs(v) do
            if type(k)=="number" then
                if not parse(value,depth+1) then all=false end
            elseif type(k)=="string" and type(value)=="boolean" then
                if value and not parse(k,depth+1) then all=false end
            else
                all=false
            end
        end
        return all
    end
    local fields=passiveFieldOverride~="" and {passiveFieldOverride} or passiveFields
    for _,name in ipairs(fields) do
        if s[name]~=nil then
            found=true
            if not parse(s[name],0) then valid=false end
        end
    end
    return keys,found and valid
end
local function passiveProtected(r,s)
    local keys,readable=readPassives(s)
    local filters=keepPassives[r]
    if not selected(filters) then return false end
    if not readable then return true,"unknown" end
    for k,on in pairs(filters) do
        if on then
            local mapped=canonicalPassive(k) or k
            if keys[k] or keys[mapped] then return true,"match" end
            if not confirmedPassives[k] and not confirmedPassives[mapped] then
                return true,"unknown"
            end
        end
    end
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
local dark=Color3.fromRGB(48,43,65)
local headerColor=Color3.fromRGB(58,48,82)
local surface=Color3.fromRGB(34,29,49)
local green=Color3.fromRGB(40,124,108)
local pink=Color3.fromRGB(239,153,213)
local white=Color3.fromRGB(250,241,255)
local muted=Color3.fromRGB(191,179,210)
local bodyFont=Enum.Font.GothamMedium
local titleFont=Enum.Font.FredokaOne
local gui=create("ScreenGui",{Name="cat ghosting-hub",DisplayOrder=100,ResetOnSpawn=false},pg)
gui.Destroying:Connect(function()
    alive=false
    for k in pairs(active) do active[k]=false end
end)
local panel=create("Frame",{
    Size=UDim2.new(0.87,0,0.88,0),AnchorPoint=Vector2.new(1,0.5),
    Position=UDim2.new(1,-10,0.5,0),BackgroundColor3=Color3.fromRGB(24,20,35),
    BorderSizePixel=0,ClipsDescendants=true
},gui)
round(panel,16)
create("UISizeConstraint",{MaxSize=Vector2.new(390,620)},panel)
create("UIStroke",{Color=Color3.fromRGB(122,87,152),Thickness=1,Transparency=0.35},panel)
local function button(parent,text,size,pos)
    local b=create("TextButton",{
        Size=size,Position=pos or UDim2.new(),Text=text,TextWrapped=true,TextSize=14,
        Font=bodyFont,TextColor3=white,BackgroundColor3=dark,BorderSizePixel=0,
        AutoButtonColor=true
    },parent)
    round(b,9)
    return b
end
local iconBox=create("Frame",{
    Size=UDim2.fromOffset(39,51),Position=UDim2.fromOffset(10,6),
    BackgroundColor3=headerColor,BorderSizePixel=0,ClipsDescendants=true
},panel)
round(iconBox,8)
-- A foto enviada está embutida neste arquivo; não depende de uma URL externa.
local photoPNG="89504e470d0a1a0a0000000d49484452000000460000006008030000009705f49d00000180504c544505040b0a08142c1e19714c30150c1b5b2c29af733917121c1812251a15250d1317182c30885932986534ca8644304a4f374756322c365656676f8b949896a895aab1a7a6b8c27d3ad0873c4c3531b0adb3f4fafde5e6e9dbe2e9b5c8d04857675666776d71886f6a734846588f8c95e6ebf3dc9144d68b42ecf4fad5d6d8d6d9e6c6c6d8262637e2974be79644ccaa95b9a898d69971cdd1e1bcbbd1f0973df5a857faa347a7d1a770acad99cdd5d0ced324162b4f6b73291934594235ecaf6fe6b190cd94ac2a3745d661a4d39b96363549aeb0c5564957c7c6c7dcc98cc5b8cc9096ada998aed7a59be5b7aeb6b6caf39d45aa669448375532595c37344e372844311b37abaac2578c92d8c4b5d1b1adb869beb18f8e53494e4a334debccb9534f6a8a778b69556f5874866a5256e0a2c83122415e355d6f5c80e2dce2f6eeebeed4c98b6e70c99390a97878d8746da3837c975c5f7398a674c3ca882b5da1a9c922413e4a837cfdead4fce4cbfcefd754b7a2d2eaedec979fe4c376fea03dbcdbbab7000012ec4944415458c355998743da6abbc0019151410823858404121246822850acac6a95252b2e04523658ab80a7d2f65cf1daf65fbfcf1b6cbfefbeed69a9077e79f67851a9542ab54ab3a155a9e16cea346abd56ab566bf506e39b376fb694f3e6ff1f157aeb1b3dbc0f1db57254ca0fd526337c5ebdb1addb048446b3a131188d16ab65eb0f47799bf2ce3798cdee70e236bdf115a44628954683de627eab33e974db2e976b03fdbded366cbd21480f453bed5e04b3f8189f8ff563368ee64992e4490e9e6330e8d728c0bc319b37359b00080403aed7a3d3698c5b069c544e88a28930cff354880c79d00f04911605c618310248bf0681529a207c703b1808ec04a2d1ddbddd582cb66d3644b6b6ec64081d05c5c785785ce0e1052f2612a228f814cc1f8190bee6a02b088477d1e4fefefb83542a9e8e99f499c856161e0f04f4d15088e2299e17a8100514c0c4bd5b914c0e7e190d5a2d80c04d1f022e80240f8f3e1e25df3b9db4908ebd3563c7c79638c28026080616f19021212e8a8a34a23512c9180c061007c3148cc60c82ec1f7d3c3939c91fd2344e7b1231972e5238b63815713ca00ac9c30b1e5e080a2621162dc7053f5b626c0eb65cd01af5208d2e0a9413e59cd274bc522cc65ca6ccb1d5620763a00f8330214539c0adc589578fad442d5d23588f235c0099546ad30e60ea6b4c43922a62118fb9b6cd1fb063af28f0e09cd01aa388f42a4e9c018c3fcc71365bc1e6074babcc403953a4393fcf1f899224566a3bae6dd75b9ddb5a14e242e8d55faf5ea310a622662d056fc17f51c8f9736020a3511508ee44cfce92c830c9fd431138526d27e8dad66d582eab8248ad25f98b0921ad2ac54babf5cadf641d44fa22779d01cc2698e6ddfe6103202054a552a9b5f6768241d7078b37db16e3fc2be6f58fb556a2f3f2d2eaf5db389608977239248d5abf113dec94e5c37d3847c556abf6a9bbe3d2f5bc593845ea558cbfd2285a8989acd7ebf3fa39062bf5334d0c307ab5293aa0d204710498e4d1eeee9e636f27b031841cca66715e891c458cbf5a21b5ec5e9fcf0bf2f44a25074b18332a881d5d3a5d768c6a8d2412683f994c065c1f86639f6fd2463a918aa7ff72420252abd86e7335c25166d304e76733399046b3dda10976f4f1e35ab1b3a82b10980e87e3b1cf8982e68f3621941440f528a1ecb43bb8b2a3c6726ca9efbfbe068cd97528ef8dce6f6ab59b2344899a36cca6d2783c66e29e751ca743eb5c570288a7043121d25586659871a9f0f9f375ee3aa752bbcde6b73b87f58f3737f0bb913c8bbedbb8bded97be7cf952e529f474a6e76741aab09de50414cc085311abcc7878814e1338399556a3de8452814080b9397a1735bbc76380300c8d1292b261259b452049d6dfb3d8ca48374f1cc471325fc6c312c2341106ea85c6b4bd0d499e3c02d2a16bc7740b0a01c5ce8bf029d662b3612c28c361b67189a548520c2b5ad90133fc0f062a8f69dba583ffdeed1cc682c1a069bcc6e0649ae3ee6c050cb321e578162b8d7b128f131ecf1fad00d35f2ba5374025376fe630b74929a2018419d53886a1f8bb7b7926cf59ceb34e07c774cadda5d3e45aab16a328d57cc5e835667726d36c5eb95ddbdb419de9edc6b82650228e93c25d599ecd66777721a5e4909e193af71e0f8f3012606e11a6790d9ed26b35994c241269fa0b3aa04c87a55e8d8c0ba07ca8ece010667637ebcaf94597ece6678d992cdff30a268194f22b98b56d3291cf9f9b850beb46f0ed8709c338482a1e921292b3ecb9bf034838bc88c51efef97ab7e802136a15c5231b17c155bee145e10fc69889349b852bbfd7afdbf032133b0ff10e18fa8022cbe590a792ee2ef28bc7d8221faea4c31ecf7d580069a44a956118c05cfdc54422c7c75756bfcff7c1eb9bd8e3502979c0249c34c539216889d1e2e82896afd71f2b82073202ba2028e55c2eed93c9f0ea4ad1ea1553b05a01919d4cda346a4a242f41801d7c73723819e61cf3c745a3b1f8bef9502178d43145e87807742551f579af144e4e65306e813008e39db4db6d27f85610480a303fbea51c5c1507d47cf3f6f1f1fbf7efddbd79196a3c9b12441035218855bf8289e45446c058e05c7ab3805942a0f1224f0aa8897c733aaad5a5dd517370e3dbdbef8fa3da1e87171302e3147ea4784112e2091fc24472199511357aab25eb2c87c369a7888411a14f272451fa46c78bce94b356ad3ab81110718783e3e01f0ee7b714727a9c179d566ba1099d4f85060fcba5e35e2905f7288345c8432a511413297049ebe087e4a83ec41e1ce8707660e138fe8d2205283ba17882b15c1dbf62feb510e4fd3dc4c7ba418aa8e3230c4d85e22d272db5f0f9dbaf2084036f39ab09494a14e3215284e001c171ebf1f1f1ab341c79ef71b6ffc7c92b455224d71811ba8b24c173c584638ee3c596d3994a152112a4040f0624e374087294419808c25cdedddf7397593b8530bc18473525d1aa8809de4357c2245fa144d08048d3744a0889c584043d302e80fd0096007122912d84b193f7c4e5a5dda374132ac12b7fb620f9780a12804c77a10a927c9a0a81d2a4d09290d6c89b12c4bb54612358c48830309dd92f97689e8222194f2098200146a43cdde90c02252c9365883b34e790f196048f13e2002c52249f48e0858882f9b74c96b360973849e1a013f2f91a53097f9d4ed330e084e550ddb377b707af49b125024df4200c7a6a51f465d6188f67daa6488a2213d590901010262eb560b6184de75339e429cf64bedea9cfbadd3449268a60194a443360118924257018df0063e1e67dc8013114fa51a5e2c83448b516a4033b9dcf07e130dfe99061f969afd7ed84ca12a8472237000160c8a530dc224c6f3a2d4338919e6a153a19f91713e7a6d3a92c9785c680f70c56f3e9d759fa0187e0e4695eb11f7a2f78ce01f30d28c54e39b009b8a7ea1412e8392184294a223765a7dd815899cda8ceaa3b9fcfe5c503014d2ffe6a3f0985995414fd6a244d69ea21e3501c42ce785c42731a9850c1d4dc3d77b7dc929f669d950c0a4ebf2eba61908056ec27248a681a4cb4444eab8a4ca7bd3988b96ef309703789439049780bc2b5e4c61e6bf2d3f3409e819d1ea60f0b3984f236b4c6b4c0e3bc884b8902601ea75302d25119101575abc5574ca28bced7af72439ef77be8798b3000d631813042a8082e2f8a9c6acb329dbadd3568cdc88fc8877c15e75f31bb8dc1f357b77bbe37c730b7db8d4d09f8382579c8b5e8b820401b4201af8a448033a55128c0ff40efe0ab92220d340779f5f424b3bdf90aa4c1306cfa9046c224d6a3a940e371c86301ac28a9a012971e590f746612ad0328e0a14088520dd9a6f204e7e1ab3c6bd417dd07b00c8402859ca92855692113c4ab90f54a11f55b9c048b2a8214471e2343455a722898e7a7a74177f53c6be4f3f9c5620126c5216395f90bd9268168d5d62b26726cb15ec621588a420aca23993aa08b50e424a9fcfcb45acde077a38e3032844c551295c10b15a622789c17962d1c618ca833f8bd550a7a98b83c1048fae05ba2e870107271f6bc5aad067f30bba0f18f654b40a691cb248cd0909c344d8b0ca360225801264b7bb55ab47bb34532ec5ce24407da77050933f88b91e983d08f031c6d21a1dd073e5d945a4532950a898e884a0fbd1730d03361f4842115ca97076f576564dc6784a937008530f9fcdeffd2f45254169a3d7b2a5d4cb40e5e183b192f622a3dcc13b948b3e0b7f9609fb479bd5cf89e68739de7d57f30b3415dc1c80707220e95269c267f1c38a1964855ba9781dc33226932b91c56b8401c9fcde6e5eeef89f9eca33c7bc5ac1461144cc37950a46132edee91745b4c40bcd4d83eec65b04f698193cb5d37fbfed2d0661bdabc76a8ef9dc6c9090abd3565f60753af2c975023b92e47c1b86097243ce1cf646093068c569fc95d03a67f715102920f6c43cc602f7a1c3c01e0bf29a0d5b25d2497ed25b47a12bf722438269753380a2683a48173511afa18260cc3d9c9c9f7c7afb3a781dc190c144abd81ac2c57dbf6258c1d930945321743ae89b656c068ff608003c3e910e69b361d9e3d37cebf9fe7bf7606725ddecd2f409dd9acb1383fefb2409820a7c6053f0ca130f56500a3d5fe51eafabadff783d727f6a5b303d17ffefd61b078e88208489f3afce4e4fcf6b15b9a200c6c410c7b01e237154ce6551a4441e2a0e0014e07ea14ec8cabc6a23b7de882468bfaacb30b03ce637d0ab135b10d87ca44ac6010e7bfa579f5153bb183ab1b0833cbe7a71a77fff1e1018a17a8747ebe6047a0120ca07e3f5a17fa7d45abbf4aad6d038e1aae31cf0ae6a9917f802ad355d2126c3c6874598e9900e6f6e2f6a20f0b4affb38231224c463171bf5f1ade964a63a6cdad146916e0eafa62da9f0323966f0c66b3d5ac3b5a72ca8c7f0b980bc0f4d7363640f869b5460308d36447636e0818e76af57ca360568dfc39d75d2c0edf7e7d5a950979d01dd9abf62fc30b377090307f8c0318ad7fdc679bd7fde678c470439fbded7c5a3dff3c39a9833472be6befc2281bdb7d2e97d35cbdcedaed7666dc3799fa08d3c4dc8a710c107e9883a6cbfd1c60b8113b723013a4d41ad391178ec9631dfad4e05966b851bdce31f61160cc415313289b3a136c761974d561246cec0bc782cdc768ba63c0a37bcf2b74d1b01a743a0b82cdcd9f56d0203e8ec7e07b98cc992f5ffa6f8301dde686693bb88d5de7f4668d5aa52fb0f40b1e1e71a3eb5b86b3d92070a6f2f3470533e8741ddd520fb6a1e7e79b8fe7f97a77026bdf97e1066c5dd1e8bb77b03699736e9d0e1c9e5117e8979717e9be32eef7c1098029f5f69ec02fab4667b0a8e5ebecb4d4e3ba3737f369df67877d637c6b8aa26b2358e2623b419d2b60d2ea557a0ce35e422f61cfbd876324f602b66f5baf37ef4091f808b9b0979f713dacdfefb1e3eb5c9f9920cc85291a8d9e1dfe3cf9e7241f8b06831b6aad4a5d125f42a1178f87b4e9699e61b8499bed4d7bd33944ee68cece1b83ee4357de83757bfac04dd618dd59f42cf9f39fd869ec6723e60a7c5083a732f44b9ca2e214695315c2e917a76fe204cefab8c7bdee2af63003d39ccfebb21d61be8cfbaeb3b3fda3c569aa48bc3f3ddd0960a09441cda6526438c3926595cae19159c084411a9665a1f703103ac4f36a0616ae3bdab0b47d61861b51c0fcdc7d9ffa71933afd1573a1b8516760682609958a80159990bb63df64e9b9ef02032c6b6340aebdd5f3f3eae67c2157970c5a537bdbfb80914fdfa73edda4deff3a54301982fee6243d6f5418ac0d1d5976d826769814efc3e57299c09d53106bde95e58fa3796d89fcd43707a267e88e0630707efd4a464d60e24839f52d1526391556e6a9729a60869336b1be7f84be47c853763e47faf56d4b240c18065d62edff3edc3bedbc7f7f7a7408e6de50a9d4fed4b738e521e5f00bd1dd730cfdb649db7eb7de67a4a54412c0014caf84b28919fad798dfc9ceeee9e0f4d7e921ba1b096caad4b6548a0ea5a15475ff89c5583f4ace361b4618584740bdce1c59a9073f9dd8fa9000a0d3d9efc3f4e97ef2104ef20c38ba0d95b6504dd11e58af77fff9f9330f5516e2efc0d6e3d29e30d75ea2bbd4fb728de3b8251473bf195d7b226f978f942ba3df47b3fdb3fdb76a15345f8e4adfcd3a1d39f6f327a350ec0eae8726bd5e3b2baf8d74272a7baeafa7439864a773f87b1fdd3d2567f78767fb1f54107e4c580887cb304577f3f921c2d8181c877829f527ed6caf8cc4112acbb6dd0ef5defb2188d2e074fff7fe919c3c4b1e8262fb673ab51a365f8c788977c01dc3ee11ebf7fa586c4ce004dbebf9da6d5fbf37270882438681be321c5e99ce14031f1dd55a47bfc134408a467580d1dae238f1c24245b47168a060722582902a4415d6e976bf0707f3c3ab2ca2f44ddb20cdbba47c7373fe494e1efefa05be7a170c98005362734e1c35cde61528556420e52b5205479476cfddebb9a7f66c368beee7dce60028953cacd77e7efc7404c641be3a8b065d4195de002305ebcf352fae6038b17235aeef2e1169a99d459704286046b8237b09902b4c1708ec44a387954fe72727ddf5f51eb83b004550a5d71bd035f475b350285c59bdb0deb2eedeb8669fa05bc8ec04f493a491df7b6905cc870f669d2e18953fd576636bca190abe804983eeb60c30e1440a8566c17ae91dd5d6e6cd7ad16da6f7d251a95488521f612ed00d00866d9e256574b1a7408012ddfea052439fd21bd0dd4be1eaf8d8eaf58f6b78b1c2b159af15985e5864894a6deceefb2c206c737d21b611dc89be83203c53283b26741f0f1874250e1cd8a72d5e3fe6208a15717269b558ac702eb32813dc2587e5f8330c88e802aa997b1b054347c14a705c816dbdfa0fc680a6da638bc5dbc36c4425cd59ad205b0148964b5bafd42b39946d3b87ce75137305d1170a000a04036e8d69438d947a15c78830591be69e1204ba303856c4b358588e1d11b8c31a8944d0280320b76b5ba7d1a1af4782c16d0da49356a55a6380b2b51539fed7c761fd5ec9a6dc174414cebfd970589408d6022b41067d4191316cee9835190d06e38829a05b7f8da382293da3dcb4299ff2413295a69608522083ae64fefdf7524a972ba33efa2246f996c3a8dd341b916068e2dbd850ad2968d8cfac411816616b38c7dab622eb276f291c875019b91146f9aac4a0d76bb406a8beca574a5acd2be6ff00d50f6f0ced21dcb10000000049454e44ae426082"
local photoRGB="201929201929513526513526ad7037513526513526201929605e6a605e6a404949332f45404949404949404949605e6aa09ba2605e6a201929201929201929201929513526ad7037d38a3fe79f5ce79f5cd3a7a1d38a3f20192999b4c3ecf3f8ecf3f8d3d8e5ecf3f8d3d8e5ecf3f8d3d8e5d3d8e5697289201929201929201929201929513526e79f5cd3a7a1af7590ddc2b2b3c5d0e79f5c513526697289ecf3f8ecf3f8ecf3f8ecf3f8ecf3f8d3d8e5b4b6cacdccd5605e6a605e6a605e6a605e6a201929d38a3fe79f5cd3a7a1e79f5cddc2b2b4b6cae79f5cad7037605e6ad3d8e5ecf3f8ecf3f8ecf3f8ecf3f8ecf3f8cdccd5b4b6ca404949605e6a6f8890332f45201929513526d3a7a1d3a7a1e79f5ce79f5cd3a7a1d38a3f605e6a605e6acdccd5ecf3f8ecf3f8ecf3f8ecf3f8ecf3f8d3d8e5b4b6ca697289605e6a6f8890605e6a332f45513526e79f5ca09ba2d3a7a1e79f5cd38a3fad7037605e6a6f8890ecf3f8d3d8e5b4b6caecf3f8b3c5d0ecf3f8ecf3f8cdccd599b4c3697289605e6a4a3552332f45201929ad7037d38a3fe79f5cd3a7a1ad7037605e6a697289b4b6cae7dfda605e6a605e6aecf3f8605e6a6f8890ecf3f8d3d8e5b4b6ca6972894a3552332f45201929201929513526332f45ad7037ad7037605e6ab4b6cab4b6cacdccd5cdccd5ddc2b2e7dfdacdccd5cdccd5d3a7a1cdccd5d3d8e5cdccd56972894a3552332f45201929201929332f45332f45404949605e6ab4b6caecf3f8cdccd599b4c3cdccd5d3d8e5a09ba2e79f5ca09ba2cdccd5ecf3f8d3d8e5b4b6caa09ba2605e6a332f45332f45201929332f45605e6aa09ba299b4c3ecf3f8ecf3f8cdccd599b4c399b4c3a09ba2af75908f6a648f6a64a09ba2b4b6ca99b4c3b3c5d0d3d8e5a09ba2332f45332f452019296f8890cdccd5cdccd5ecf3f8d3d8e5ecf3f8cdccd5cdccd5d3d8e5b3c5d0a09ba2a09ba299b4c399b4c399b4c3b3c5d0ecf3f8d3d8e5cdccd5404949201929332f45cdccd56f8890cdccd5ecf3f8d3d8e5ecf3f8b4b6cacdccd5b4b6cacdccd5e7dfdad3d8e5d3d8e5ecf3f8cdccd5d3d8e5ecf3f8d3d8e5ecf3f86f8890201929404949a09ba2cdccd5ecf3f8b4b6cae7dfdaecf3f8b4b6cab4b6ca8f6a64cdccd5e7dfdae7dfdad3a7a1cdccd5cdccd5ecf3f8ecf3f8d3d8e5ecf3f8b4b6ca332f45332f45a09ba2ecf3f8d3d8e5b4b6caecf3f8ecf3f8b4b6cab4b6ca605e6aa09ba2e7dfdaddc2b28f6a64a09ba2e7dfdad3d8e5ecf3f8cdccd5e7dfdad3d8e56972894049498f6a64ecf3f8ecf3f8cdccd5e7dfdacdccd5b4b6cab4b6cad3a7a1a09ba2a09ba28f6a64513526a09ba2ecf3f8d3d8e5ecf3f8cdccd5cdccd5cdccd5b4b6ca201929404949a09ba2d3d8e5cdccd5ecf3f8d3d8e599b4c399b4c3e7dfdaddc2b2ddc2b2d3a7a1a09ba2d3d8e5b3c5d0ecf3f8ecf3f8cdccd5d3d8e5d3d8e599b4c3201929201929404949a09ba269728999b4c399b4c3b4b6cae7dfdae7dfdaddc2b2e7dfdad3a7a1d3a7a1b3c5d0b3c5d0ecf3f8b4b6cab4b6cab4b6cab3c5d0a09ba22019292019294a3552605e6a4a3552a09ba2cdccd5d3a7a1e7dfdae7dfdae7dfdaddc2b2d3a7a1d3a7a1a09ba2d3d8e5b4b6cab3c5d0b4b6caa09ba2332f45332f45201929201929332f454a3552605e6aa09ba2e7dfdaaf7590d3a7a1ddc2b2ddc2b2d3a7a1ddc2b2af7590a09ba26f8890605e6aa09ba2605e6a332f45201929201929201929201929332f454a3552605e6a6f8890e7dfdaaf7590ddc2b28f6a648f6a64d3a7a1d3a7a1af75908f6a64605e6a605e6a4a35524a3552332f45201929201929201929332f45201929605e6a605e6a6f8890e7dfdaaf7590e7dfdad3a7a18f6a64d3a7a1ddc2b2ddc2b2a09ba26972894a35524a35524a3552332f45201929201929605e6ab4b6ca605e6a605e6a697289605e6addc2b2d3a7a1e7dfdad3a7a18f6a64d3a7a1ddc2b2af7590a09ba26972898f6a64ad7037ad7037ad7037513526513526404949d3d8e5ecf3f88f6a64697289697289605e6aa09ba2a09ba2af7590d3a7a18f6a64af7590605e6a697289697289ad7037e79f5cd3a7a1d3a7a1e79f5c513526605e6ad3d8e5605e6aa09ba2b4b6ca697289a09ba26f8890605e6a605e6a8f6a64e7dfdad3a7a1a09ba2697289605e6ad38a3fe79f5c99b4c3b4b6cae79f5c201929697289d3d8e5a09ba2ddc2b2a09ba2605e6a99b4c3ecf3f8ecf3f8b3c5d0a09ba2605e6a605e6a6f8890605e6aad7037e79f5ce79f5cd3a7a1d3a7a1e79f5cad7037605e6ad3d8e5ddc2b2d3a7a1605e6a605e6a6f8890605e6a605e6aa09ba2ecf3f8cdccd56f8890697289605e6ad38a3fe79f5ce79f5ce79f5ce79f5ce79f5c513526332f45a09ba2605e6a4a3552605e6a605e6aa09ba2a09ba26f8890605e6a605e6a6f88906972894049498f6a64e79f5cd3a7a1d3a7a1e79f5ce79f5ce79f5cd38a3f201929201929332f45332f45605e6aa09ba2605e6a6f8890605e6a605e6aa09ba2605e6a4049494a3552605e6aad7037d3a7a1e79f5ce79f5ce79f5cd38a3f513526201929201929201929404949404949a09ba2a09ba2332f45404949404949605e6a605e6a605e6a201929201929332f45d38a3fd38a3fd38a3fd38a3f513526201929201929201929201929332f45605e6a605e6a332f45201929201929332f45a09ba2b4b6ca332f45201929201929201929513526201929201929513526201929201929"
local function unhex(s)
    return (s:gsub("..",function(h) return string.char(tonumber(h,16)) end))
end
local function fallbackPhoto()
    if not alive or not iconBox.Parent or iconBox:FindFirstChild("PhotoPixels") then return end
    local pixels=create("Frame",{Name="PhotoPixels",Size=UDim2.fromScale(1,1),BackgroundTransparency=1},iconBox)
    local w,h=22,30
    local bytes=unhex(photoRGB)
    for y=0,h-1 do
        local x=0
        while x<w do
            local i=(y*w+x)*3+1
            local rr,gg,bb=bytes:byte(i,i+2)
            local run=1
            while x+run<w do
                local j=i+run*3
                local r2,g2,b2=bytes:byte(j,j+2)
                if r2~=rr or g2~=gg or b2~=bb then break end
                run+=1
            end
            create("Frame",{BorderSizePixel=0,BackgroundColor3=Color3.fromRGB(rr,gg,bb),
                Position=UDim2.fromScale(x/w,y/h),Size=UDim2.fromScale(run/w,1/h)},pixels)
            x+=run
        end
    end
end
task.spawn(function()
    -- Usa o arquivo local do próprio executor se a função de imagem estiver disponível.
    local ok,asset=pcall(function()
        local loader=getcustomasset or getsynasset
        if type(loader)~="function" or type(writefile)~="function" then return nil end
        local name="catghosting_header_80296.png"
        writefile(name,unhex(photoPNG))
        return loader(name)
    end)
    if not alive then return end
    if ok and type(asset)=="string" and asset~="" then
        local img=create("ImageLabel",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,
            Image=asset,ScaleType=Enum.ScaleType.Fit},iconBox)
        round(img,8)
        task.wait(3)
        if alive and not img.IsLoaded then img:Destroy(); fallbackPhoto() end
    else fallbackPhoto() end
end)
create("TextLabel",{
    Size=UDim2.new(1,-143,0,59),Position=UDim2.fromOffset(56,1),
    BackgroundTransparency=1,TextColor3=pink,Text="cat ghosting-hub",
    Font=titleFont,TextSize=18,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left
},panel)
local mini=button(panel,"−",UDim2.fromOffset(32,34),UDim2.new(1,-76,0,14))
local hide=button(panel,"×",UDim2.fromOffset(32,34),UDim2.new(1,-38,0,14))
local open=button(gui,"cat",UDim2.fromOffset(55,44),UDim2.new(1,-65,0.5,0))
open.Font=titleFont
open.TextColor3=pink
open.Visible=false
local status=create("TextLabel",{
    Position=UDim2.fromOffset(10,62),Size=UDim2.new(1,-20,0,45),
    BackgroundColor3=surface,TextColor3=muted,TextSize=12,TextWrapped=true,
    Font=bodyFont,Text="Pronto. Carregando catálogo."
},panel)
round(status,8)
local scroll=create("ScrollingFrame",{
    Position=UDim2.fromOffset(10,114),Size=UDim2.new(1,-20,1,-124),
    BackgroundTransparency=1,BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,
    CanvasSize=UDim2.new(),ScrollBarThickness=4,ScrollBarImageColor3=pink
},panel)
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
        LayoutOrder=order,BackgroundTransparency=1,TextColor3=muted,
        Font=bodyFont,TextSize=12,TextWrapped=true,Text=t,TextXAlignment=Enum.TextXAlignment.Left
    },parent or currentParent)
    return label
end
local function inputRow(placeholder,parent)
    order+=1
    local b=create("TextBox",{Size=UDim2.new(1,0,0,38),LayoutOrder=order,
        BackgroundColor3=dark,TextColor3=white,PlaceholderColor3=muted,Text="",
        PlaceholderText=placeholder,TextSize=13,Font=bodyFont,ClearTextOnFocus=false,
        BorderSizePixel=0
    },parent or currentParent)
    round(b)
    return b
end
local function section(t,parent,expanded,suffix)
    order+=1
    local card=create("Frame",{LayoutOrder=order,Size=UDim2.new(1,parent and 0 or -6,0,42),
        BackgroundColor3=surface,BorderSizePixel=0},parent or scroll)
    round(card,10)
    local head=button(card,"",UDim2.new(1,0,0,42))
    head.BackgroundColor3=headerColor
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

local protectBody=section("PROTEÇÃO POR PASSIVA",nil,false,function()
    local n=0
    for _,r in ipairs(rarities) do n+=count(keepPassives[r]) end
    return n>0 and ("  • "..n) or ""
end)
textRow("Escolha a raridade e as passivas a preservar. Uma raridade não altera a outra.",protectBody,46)
local scanReport=textRow("Leia o inventário para descobrir outras passivas.",protectBody,45)
local scanBusy=false
local fieldReport
local function scanInventory()
    if scanBusy then return end
    scanBusy=true
    local out,err=request(dojo,"state")
    if not alive then return end
    scanBusy=false
    local st=stateFrom(out)
    if not st then say(err or "Inventário indisponível."); return end
    local total,readable=0,0
    local detected={}
    local sampleFields={}
    for _,s in pairs(st.spirits) do
        if type(s)=="table" then
            total+=1
            local keys,known=readPassives(s)
            if known then readable+=1 end
            for k in pairs(keys) do detected[k]=true end
            for k,v in pairs(s) do
                if type(k)=="string" and (type(v)=="string" or type(v)=="number" or type(v)=="boolean" or type(v)=="table") then
                    sampleFields[k]=true
                end
            end
        end
    end
    local labels={}
    for k in pairs(detected) do table.insert(labels,passiveOptions[k] or k) end
    table.sort(labels)
    local list=#labels>0 and table.concat(labels,", ") or "nenhuma identificada"
    scanReport.Text="Leitura: "..readable.."/"..total.." espíritos. Passivas: "..list
    scanReport.Size=UDim2.new(1,0,0,math.min(112,45+math.floor(#list/30)*15))
    local fields={}
    for k in pairs(sampleFields) do table.insert(fields,k) end
    table.sort(fields)
    local fieldText=table.concat(fields,", ")
    if fieldReport then
        fieldReport.Text="Campos encontrados: "..fieldText:sub(1,260)
        fieldReport.Size=UDim2.new(1,0,0,math.min(130,40+math.floor(#fieldText/33)*14))
    end
    print("[cat ghosting-hub] Campos do inventário: "..fieldText)
    if readable<total then
        say("Algumas passivas não puderam ser lidas; filtros ativos as preservam.")
    else
        say("Passivas do inventário atualizadas.")
    end
    refresh()
end
row("Ler passivas do inventário",protectBody).Activated:Connect(function()
    task.spawn(scanInventory)
end)
local manual=inputRow("Outra passiva: nome ou ID exato",protectBody)
row("Adicionar passiva à lista",protectBody).Activated:Connect(function()
    local name=manual.Text
    if #name==0 or #name>64 then say("Informe o nome ou ID da passiva."); return end
    local k=rememberPassive(name,false)
    if not k or k=="" or not passiveOptions[k] then
        say("Passiva inválida ou ID sem tradução no catálogo.")
        return
    end
    manual.Text=""
    say("Passiva adicionada. Escolha a raridade para protegê-la.")
    refresh()
end)
local diag=section("DIAGNÓSTICO DE PASSIVAS",protectBody,false)
textRow("Opcional: só informe o campo interno da passiva se ele for confirmado. Por padrão a leitura é automática.",diag,62)
fieldReport=textRow("Os nomes dos campos aparecerão após ler o inventário.",diag,42)
local passiveInput=inputRow("Campo interno (opcional)",diag)
row("Aplicar campo / voltar ao automático",diag).Activated:Connect(function()
    local value=passiveInput.Text
    if #value>48 or (value~="" and not value:match("^[%w_]+$")) then
        say("Campo inválido."); return
    end
    if value~=passiveFieldOverride then
        pauseRelease()
        passiveFieldOverride=value
        confirmedPassives={}
        refresh()
    end
    task.spawn(scanInventory)
end)
local function options()
    local list={"rainbow"}
    local rest={}
    for k in pairs(passiveOptions) do if k~="rainbow" then table.insert(rest,k) end end
    table.sort(rest,function(a,b) return passiveOptions[a]<passiveOptions[b] end)
    for _,k in ipairs(rest) do table.insert(list,k) end
    return list
end
for _,r in ipairs(rarities) do
    local rarityBody=section(r,protectBody,false,function()
        local n=count(keepPassives[r])
        return n>0 and ("  • "..n.." protegida(s)") or ""
    end)
    local focus="rainbow"
    local selector=row("",rarityBody)
    local flag=row("",rarityBody)
    local chosen=textRow("",rarityBody,42)
    local function draw()
        local name=passiveOptions[focus] or focus
        selector.Text="Passiva: "..name.."  >"
        local enabled=keepPassives[r][focus]==true
        flag.Text=(enabled and "✓ Preservar" or "○ Preservar").."  |  "..(enabled and "ON" or "OFF")
        flag.BackgroundColor3=enabled and green or dark
        local labels={}
        for key,on in pairs(keepPassives[r]) do
            if on then table.insert(labels,passiveOptions[key] or key) end
        end
        table.sort(labels)
        local summary=#labels>0 and table.concat(labels,", ") or "nenhuma"
        chosen.Text="Protegidas: "..summary
        chosen.Size=UDim2.new(1,0,0,math.min(98,40+math.floor(#summary/35)*14))
    end
    selector.Activated:Connect(function()
        local list=options()
        local index=1
        for i,k in ipairs(list) do if focus==k then index=i; break end end
        focus=list[index%#list+1]
        draw()
    end)
    flag.Activated:Connect(function()
        local wasActive=active.release
        keepPassives[r][focus]=not keepPassives[r][focus]
        pauseRelease()
        refresh()
        say((keepPassives[r][focus] and "Proteção ativada: " or "Proteção removida: ")..r.." / "..(passiveOptions[focus] or focus)..(wasActive and ". Confirme a libertação novamente." or ""))
    end)
    table.insert(redraw,draw)
    draw()
end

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
    -- Aprende nomes observáveis antes de aplicar as regras.
    for _,s in pairs(st.spirits) do
        if type(s)=="table" then readPassives(s) end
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
        elseif kept>0 then say("Proteção por passiva: "..kept.." preservados.")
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
        say("Libertação: "..#uids.." solicitados; "..kept.." preservados por passiva.")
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
