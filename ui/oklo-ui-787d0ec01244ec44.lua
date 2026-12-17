local env = if getgenv then getgenv() else _G
env.__OkloTesterTag = nil
local slot = env.__OkloCard
if slot then
    if slot.touch then slot.touch() end
    slot.card.progress("Starting the interface", 0.7)
    task.wait()
end
local function __buildOkloUi()
local modules = {}
local loaded = {}
local function import(name)
    local cached = loaded[name]
    if cached ~= nil then
        return cached
    end
    local value = modules[name](import)
    loaded[name] = value
    return value
end
do
(function()
modules["lib"] = function(...)
local import = ...
local Builder = import("backend/builder")
local Cleaner = import("backend/cleaner")
local Color = import("shared/color")
local Context = import("backend/context")
local Fonts = import("backend/fonts")
local Frames = import("backend/frames")
local FreshStart = import("backend/freshstart")
local Loading = import("frontend/loading")
local Instances = import("backend/instances")
local Keys = import("backend/keys")
local Storage = import("backend/storage")
local App = import("frontend/app")
















local Oklo = {}
FreshStart.run()
function Oklo.new(options)
local services = Context.new(options)
local function destroy()
Cleaner.destroy(services.scope)
end
Cleaner.add(services.scope, Instances.claim(services.options.id, destroy))
local app = App.new(services)
local ui = table.clone((Builder.new(services)) )
ui.start = app.start
ui.onFrame = Frames.new(services.scope, app.isVisible).onFrame
ui.isVisible = app.isVisible
ui.setVisible = app.setVisible
ui.setWidth = app.setWidth
ui.autoLoad = app.autoLoad
ui.unload = app.unload
ui.panel = app.panel
ui.destroy = destroy
ui.notify = app.host.notify
ui.openPopup = app.host.openPopup
ui.closePopup = app.host.closePopup
ui.goTo = app.host.goTo
ui.info = function(title, lines, width)
app.host.openPopup("info", { title = title, lines = lines, width = width })
end
return table.freeze(ui)
end
Oklo.Color = Color
Oklo.Fonts = Fonts
Oklo.Keys = Keys
Oklo.Loading = Loading
Oklo.Storage = Storage
return table.freeze(Oklo)
end
modules["backend/account"] = function(...)
local import = ...
local Env = import("backend/env")
local Json = import("backend/json")
local Signal = import("backend/signal")
local SITE = "https://oklo.lol/wp-json/oklo/v1/"
local GAMES = { ["oklo: PB"] = "basketball", ["oklo: SAKTK51"] = "area51", ["oklo: BU"] = "booga", ["oklo: HBE"] = "hitbox" }
local Account = {}
local function scriptKey()
local value = Env.globals.lp_key
local trimmed = if type(value) == "string" then string.match(value, "^%s*(.-)%s*$") else nil
return if trimmed ~= "" then trimmed else nil
end
local function post(route, body)
local request, text = Env.request, Json.encode(body)
if not request or not text then
return nil
end
local ok, response = pcall(request, { Url = SITE .. route, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = text })
if not ok or type(response) ~= "table" or response.StatusCode ~= 200 then
return nil
end
return Json.decode(response.Body)
end
local function text(value)
return if type(value) == "string" and value ~= "" then value else nil
end
local function read(answer)
if not answer or type(answer.found) ~= "boolean" then
return { state = "offline" }
end
if not answer.found then
return { state = "missing" }
end
local left = tonumber(answer.left)
return {
state = "ready",
plan = text(answer.plan) or "Key",
status = text(answer.status) or "Active",
name = text(answer.name),
total = tonumber(answer.total),
expires = if left then os.time() + left else tonumber(answer.ends),
isWaitingToStart = answer.starts == true,
}
end
function Account.new()
return { info = { state = "none" }, changed = Signal.new() }
end
function Account.show(account, info)
account.info = info
Signal.fire(account.changed, info)
end
function Account.load(account)
local key = scriptKey()
local state = account.info.state
if not key or (state ~= "none" and state ~= "offline") then
return
end
Account.show(account, { state = "loading" })
task.spawn(function()
Account.show(account, read(post("mine", { key = key })))
end)
end
function Account.report(title)
local name = GAMES[title]
if name then
task.spawn(post, "run", { key = scriptKey() or "", game = name })
end
end
return table.freeze(Account)
end
modules["backend/antiafk"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local AntiAfk = {}
function AntiAfk.start(scope, settings)
local player = Env.service("Players").LocalPlayer
Cleaner.add(scope, player.Idled:Connect(function(_time)
if settings.values.antiAfk ~= true then
return
end
local user = Env.service("VirtualUser")
user:CaptureController()
user:ClickButton2(Vector2.zero)
end))
end
return table.freeze(AntiAfk)
end
modules["backend/assets"] = function(...)
local import = ...
local Base64 = import("shared/base64")
local Env = import("backend/env")
local Storage = import("backend/storage")
local FOLDER = "oklo scripts/ui"
local REMOTE = "https://raw.githubusercontent.com/okdude42/main-scripts/main/Assets/"
local PREFETCH_TIMEOUT = 1.5

local loaded = {}
local inFlight = {}
local Assets = {}
local usable = Env.customAsset ~= nil and Env.writeFile ~= nil
local function fetchRemote(name)
local target = REMOTE .. name
local req = Env.request
if req then
local ok, res = pcall(req, { Url = target, Method = "GET" })
if ok and type(res) == "table" then
local body = res.Body or res.body
if type(body) == "string" and #body > 8 and string.sub(body, 1, 4) == "\137PNG" then
return body
end
end
end
local ok, body = pcall(function()
return (game ):HttpGet(target)
end)
if ok and type(body) == "string" and #body > 8 and string.sub(body, 1, 4) == "\137PNG" then
return body
end
return nil
end
local function register(path)
local customAsset = Env.customAsset
if not customAsset or not Storage.exists(path) then
return ""
end
local ok, url = pcall(customAsset, path)
return if ok then url else ""
end
local function ensure(file)
local path = `{FOLDER}/{file.name}`
if Storage.exists(path) then
return path
end
if inFlight[file.name] then
local waitEnd = os.clock() + PREFETCH_TIMEOUT
while inFlight[file.name] and os.clock() < waitEnd do
task.wait()
end
return path
end
inFlight[file.name] = true
local content = if file.data ~= "" then Base64.decode(file.data) else fetchRemote(file.name)
if content then
Storage.write(path, content)
end
inFlight[file.name] = nil
return path
end
local function url(file)
local known = loaded[file.name]
if known then
return known
end
if not usable then
return ""
end
local path = ensure(file)
local made = register(path)
loaded[file.name] = made
return made
end
function Assets.prefetch(files, waitReady)
if not usable then
return
end
local pending = 0
for _, file in files do
local name = file.name
if not loaded[name] and not inFlight[name] then
local path = `{FOLDER}/{name}`
if not Storage.exists(path) then
pending += 1
inFlight[name] = true
task.spawn(function()
local content = if file.data ~= "" then Base64.decode(file.data) else fetchRemote(name)
if content then
Storage.write(path, content)
end
inFlight[name] = nil
pending -= 1
end)
end
end
end
if pending > 0 and waitReady ~= false then
local deadline = os.clock() + PREFETCH_TIMEOUT
while pending > 0 and os.clock() < deadline do
task.wait()
end
end
end
function Assets.file(file)
return url(file)
end
return table.freeze(Assets)
end
modules["backend/binds"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Keys = import("backend/keys")
local Settings = import("backend/settings")
local Signal = import("backend/signal")

local userInput = Env.service("UserInputService")
local Binds = {}
function Binds.new(customTyping)
return {
capture = nil,
captureChanged = Signal.new(),
isTyping = function()
if userInput:GetFocusedTextBox() ~= nil then
return true
end
return customTyping ~= nil and customTyping()
end,
}
end
local function finish(binds, key)
local capture = binds.capture
if not capture then
return
end
binds.capture = nil
capture.finish(key)
Signal.fire(binds.captureChanged, nil)
end
function Binds.capture(binds, id, done)
finish(binds, nil)
binds.capture = { id = id, finish = done }
Signal.fire(binds.captureChanged, id)
end
function Binds.start(scope, binds, settings, handlers)
Cleaner.add(scope, userInput.InputBegan:Connect(function(input)
local key = Keys.nameOf(input)
if not key then
return
end
if binds.capture then
if key == "Escape" then
finish(binds, nil)
else
finish(binds, if key == "Backspace" then "" else key)
end
return
end
if binds.isTyping() then
return
end
if key == "Escape" then
handlers.onEscape()
end
if key == Keys.normalize(Settings.get(settings, "keybind")) then
handlers.onMenu()
return
end
for id, bound in settings.binds do
if bound == key then
handlers.onTrigger(id)
end
end
end))
end
return table.freeze(Binds)
end
modules["backend/builder"] = function(...)
local import = ...
local Account = import("backend/account")
local Flags = import("backend/flags")
local Schema = import("backend/schema")
local Settings = import("backend/settings")
local Signal = import("backend/signal")
local Section = import("backend/builder/section")















local Builder = {}
function Builder.new(services)
local schema, flags, settings = services.schema, services.flags, services.settings
if not services.options.noSidebar then
Schema.page(schema, "Home")
end
local function tab(name, options)
local page = Schema.page(schema, name, options)
local function section(title)
return Section.new(services, page, function()
return Schema.section(page, title).rows
end)
end
local made = table.clone((section("")) )
made.section = section
return table.freeze(made)
end
return table.freeze({
tab = tab,
flag = function(name, default, save)
Flags.define(flags, name, default, save ~= false)
end,
get = function(flag)
return Flags.get(flags, flag)
end,
set = function(flag, value)
Flags.set(flags, flag, value)
end,
onChange = function(listener)
Signal.connect(services.scope, flags.changed, listener)
end,
setting = function(key)
return Settings.get(settings, key)
end,
setSetting = function(key, value)
Settings.set(settings, key, value)
end,
updates = function(updates)
services.content.updates = updates
end,
sidebar = function(block)
services.content.sidebar = block
end,
popup = function(name, definition)
services.content.popups[name] = definition
end,
editPages = function(edits)
Schema.edit(schema, edits)
end,
setAccount = function(info)
Account.show(services.account, info)
end,
})
end
return table.freeze(Builder)
end
modules["backend/builder/normalize"] = function(...)
local import = ...
local Walk = import("backend/schema/walk")
local COLUMNS = 2
local function copies(list, fill)
local made = table.create(#list)
for i, item in list do
local copy = table.clone(item )
fill(copy)
made[i] = copy 
end
return made
end
local function chip(item)
item.toggle = table.clone(item.toggle)
item.toggle.kind = "toggle"
end
local FILL = {
advanced = function(control)
control.controls = table.clone(control.controls or {})
control.isOpen = control.isOpen == true
end,
cards = function(control)
control.columns = control.columns or COLUMNS
control.items = copies(control.items, function(card)
card.controls = card.controls or {}
card.advanced = card.advanced or {}
card.isOpen = card.isOpen == true
if card.master then
local master = table.clone(card.master)
master.kind = "toggle"
master.name = master.name or card.title
card.master = master
end
end)
end,
chips = function(control)
control.items = copies(control.items, chip)
end,
list = function(control)
control.items = copies(control.items, function(row)
row.controls = row.controls or {}
end)
end,
palette = function(control)
control.items = copies(control.items, function(item)
item.kind = "color"
end)
end,
matrix = function(control)
control.rows = copies(control.rows, function(row)
row.cells = table.clone(row.cells)
for i, cell in row.cells do
if cell then
local copy = table.clone(cell )
chip(copy)
row.cells[i] = copy
end
end
end)
end,
}
local Normalize = {}
function Normalize.apply(control)
Walk.each(control, function(child)
local fill = FILL[child.kind]
if fill then
fill(child)
end
end)
end
return table.freeze(Normalize)
end
modules["backend/builder/section"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Schema = import("backend/schema")
local Walk = import("backend/schema/walk")
local Normalize = import("backend/builder/normalize")























local Section = {}
local function seedKeys(settings, control)
local function seed(id, key)
if id and key and settings.binds[id] == nil then
settings.binds[id] = key
end
end
Walk.each(control, function(child)
seed(Schema.bindId(child), child.key)
if child.kind == "grid" then
for _, item in child.items do
seed(if item.bind then `bind:{item.bind}` else nil, item.key)
end
end
end)
end
local function handle(flags, control)
local flag = control.flag
return table.freeze({
flag = flag,
get = function()
return if flag then Flags.get(flags, flag) else nil
end,
set = function(value)
if flag then
Flags.set(flags, flag, value)
end
end,
})
end
function Section.new(services, page, list)
local function add(control)
Normalize.apply(control)
Schema.add(services.schema, services.flags, page, list(), control)
seedKeys(services.settings, control)
return handle(services.flags, control)
end
local function of(kind)
return function(fields)
local control = table.clone(fields )
control.kind = kind
return add(control)
end
end
return (table.freeze({
add = add,
toggle = of("toggle"),
slider = of("slider"),
dropdown = of("dropdown"),
segment = of("segment"),
color = of("color"),
button = of("button"),
input = of("input"),
label = of("label"),
pair = function(left, right)
return add({ kind = "pair", left = table.clone(left), right = table.clone(right) })
end,
advanced = function(title)
local group = { kind = "advanced", name = title, controls = {}, isOpen = false }
add(group)
return Section.new(services, page, function()
return group.controls
end)
end,
grid = of("grid"),
presets = of("presets"),
cards = of("cards"),
chips = of("chips"),
list = of("list"),
palette = of("palette"),
hero = of("hero"),
matrix = of("matrix"),
custom = of("custom"),
})) 
end
return table.freeze(Section)
end
modules["backend/canvas"] = function(...)
local import = ...
local Pool = import("backend/canvas/pool")
local Shapes = import("backend/canvas/shapes")
local World = import("backend/canvas/world")

local Canvas = {}
function Canvas.new(scope, camera)
local pool = Pool.new(scope)
local shapes = Shapes.new(pool)
local canvas = table.clone(shapes )
for name, member in (World.new(shapes, camera))  do
canvas[name] = member
end
canvas.finish = pool.finish
return table.freeze(canvas)
end
return table.freeze(Canvas)
end
modules["backend/canvas/pool"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local KINDS = { "Line", "Circle", "Square", "Quad", "Triangle", "Text" }

local Pool = {}
function Pool.new(scope)
local drawing = Env.drawing
local items = {}
local used = {}
local shown = {}
for _, kind in KINDS do
items[kind], used[kind], shown[kind] = {}, 0, 0
end
Cleaner.add(scope, function()
for kind, list in items do
for _, item in list do
pcall(function()
item.Visible = false
if item.Remove then
item:Remove()
elseif item.Destroy then
item:Destroy()
end
end)
end
table.clear(list)
used[kind] = 0
shown[kind] = 0
end
end)
return {
acquire = function(kind)
local list = items[kind]
local at = used[kind] + 1
used[kind] = at
local item = list[at]
if not item then
local isMade, made = false, nil
if drawing then
isMade, made = pcall(drawing.new, kind)
end
item = if isMade then made else {}
list[at] = item
end
item.Visible = true
return item
end,
finish = function()
for kind, list in items do
for i = used[kind] + 1, shown[kind] do
list[i].Visible = false
end
shown[kind], used[kind] = used[kind], 0
end
end,
}
end
return table.freeze(Pool)
end
modules["backend/canvas/shapes"] = function(...)
local SIDES = 40
local PAD = 4
local PULSE = 3














local Shapes = {}
function Shapes.new(pool)
local function paint(item, color, alpha, thickness)
item.Color = color
item.Transparency = alpha
item.Thickness = thickness or 1
return item
end
local function filled(kind, color, alpha)
local item = pool.acquire(kind)
item.Filled = true
return paint(item, color, alpha)
end
local function outlined(kind, color, alpha, thickness)
local item = pool.acquire(kind)
item.Filled = false
return paint(item, color, alpha, thickness)
end
local function measure(value, size)
local item = pool.acquire("Text")
item.Text, item.Size = value, size
local bounds = item.TextBounds
item.Visible = false
return if typeof(bounds) == "Vector2" then bounds else Vector2.zero
end
local function text(position, size, color, alpha, value, isCentered, font)
local item = paint(pool.acquire("Text"), color, alpha)
item.Text, item.Size, item.Position = value, size, position
item.Center, item.Outline = isCentered == true, true
item.Font = font or 0
end
local function filledRect(position, size, color, alpha)
local item = filled("Square", color, alpha)
item.Position, item.Size = position, size
end
local function label(center, size, color, value, background, backgroundAlpha)
local bounds = measure(value, size)
filledRect(center - bounds / 2 - Vector2.new(PAD, PAD / 2), bounds + Vector2.new(PAD * 2, PAD), background, backgroundAlpha)
text(center - Vector2.new(0, bounds.Y / 2), size, color, 1, value, true)
end
return {
line = function(from, to, color, alpha, thickness)
local item = paint(pool.acquire("Line"), color, alpha, thickness)
item.From, item.To = from, to
end,
circle = function(center, radius, color, alpha, thickness)
local item = outlined("Circle", color, alpha, thickness)
item.Position, item.Radius, item.NumSides = center, radius, SIDES
end,
filledCircle = function(center, radius, color, alpha)
local item = filled("Circle", color, alpha)
item.Position, item.Radius, item.NumSides = center, radius, SIDES
end,
rect = function(position, size, color, alpha, thickness)
local item = outlined("Square", color, alpha, thickness)
item.Position, item.Size = position, size
end,
filledRect = filledRect,
quad = function(a, b, c, d, color, alpha, thickness)
local item = outlined("Quad", color, alpha, thickness)
item.PointA, item.PointB, item.PointC, item.PointD = a, b, c, d
end,
filledQuad = function(a, b, c, d, color, alpha)
local item = filled("Quad", color, alpha)
item.PointA, item.PointB, item.PointC, item.PointD = a, b, c, d
end,
filledTriangle = function(a, b, c, color, alpha)
local item = filled("Triangle", color, alpha)
item.PointA, item.PointB, item.PointC = a, b, c
end,
text = text,
measure = measure,
label = label,
glowLabel = function(center, size, value, fill, from, to, now)
label(center, size, from:Lerp(to, math.sin(now * PULSE) * 0.5 + 0.5), value, fill, 0.85)
end,
}
end
return table.freeze(Shapes)
end
modules["backend/canvas/world"] = function(...)
local HEALTH_WIDTH = 3
local HEALTH_GAP = 4
local EDGES = { { 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 }, { 5, 6 }, { 6, 8 }, { 8, 7 }, { 7, 5 }, { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 } }
local GOOD, BAD = Color3.fromRGB(80, 220, 120), Color3.fromRGB(230, 70, 70)







local World = {}
function World.new(shapes, camera)
local flat = {}
local function project(point)
local current = camera()
if not current then
return nil, 0
end
local at, isOn = current:WorldToViewportPoint(point)
return if isOn then Vector2.new(at.X, at.Y) else nil, at.Z
end
local function bounds(points)
local low, high = points[1], points[1]
for _, point in points do
low, high = low:Min(point), high:Max(point)
end
return low, high
end
local function screenBox(isFlat, points, lineColor, lineAlpha, fillColor, fillAlpha, health, velocity, thickness)
local low, high = bounds(points)
local line = thickness or 1
if isFlat then
if fillAlpha > 0 then
shapes.filledRect(low, high - low, fillColor, fillAlpha)
end
shapes.rect(low, high - low, lineColor, lineAlpha, line)
else
for _, edge in EDGES do
shapes.line(points[edge[1]], points[edge[2]], lineColor, lineAlpha, line)
end
end
if health then
local x = low.X - HEALTH_GAP
local share = math.clamp(health, 0, 1)
shapes.line(Vector2.new(x, high.Y), Vector2.new(x, low.Y), BAD, 0.6, HEALTH_WIDTH)
shapes.line(Vector2.new(x, high.Y), Vector2.new(x, high.Y - (high.Y - low.Y) * share), GOOD, 1, HEALTH_WIDTH)
end
if velocity then
local centre = (low + high) / 2
shapes.line(centre, centre + velocity, lineColor, lineAlpha, line)
end
end
return {
project = project,
screenBox = screenBox,
worldBox = function(isFlat, corners, lineColor, lineAlpha, fillColor, fillAlpha, health, velocity, thickness)
table.clear(flat)
for _, corner in corners do
local at = project(corner)
if not at then
return
end
table.insert(flat, at)
end
local push = if velocity and #corners > 0 then project(corners[1] + velocity) else nil
screenBox(isFlat, flat, lineColor, lineAlpha, fillColor, fillAlpha, health, if push then push - flat[1] else nil, thickness)
end,
worldPath = function(points, color, alpha, thickness)
local previous = nil
for _, point in points do
local at = project(point)
if at and previous then
shapes.line(previous, at, color, alpha, thickness)
end
previous = at
end
end,
worldText = function(point, size, color, alpha, value, font)
local at = project(point)
if at then
shapes.text(at, size, color, alpha, value, true, font)
end
end,
}
end
return table.freeze(World)
end
modules["backend/cleaner"] = function(...)
local Cleaner = {}
local function release(item)
local kind = typeof(item)
if kind == "RBXScriptConnection" then
(item ):Disconnect()
elseif kind == "Instance" then
(item ):Destroy()
elseif kind == "thread" then
if item ~= coroutine.running() then
task.cancel(item )
end
else
(item )()
end
end
function Cleaner.new(parent)
local scope = { items = {}, children = {}, parent = parent, closed = false }
if parent then
table.insert(parent.children, scope)
end
return scope
end
function Cleaner.add(scope, item)
if scope.closed then
release(item )
else
table.insert(scope.items, item )
end
return item
end
function Cleaner.destroy(scope)
if scope.closed then
return
end
scope.closed = true
local parent = scope.parent
if parent and not parent.closed then
local at = table.find(parent.children, scope)
if at then
table.remove(parent.children, at)
end
end
for i = #scope.children, 1, -1 do
Cleaner.destroy(scope.children[i])
end
for i = #scope.items, 1, -1 do
local ok, problem = pcall(release, scope.items[i])
if not ok then
warn(problem)
end
end
table.clear(scope.children)
table.clear(scope.items)
end
function Cleaner.queue(scope, run)
local isQueued = false
return function()
if isQueued then
return
end
isQueued = true
task.defer(function()
isQueued = false
if not scope.closed then
run()
end
end)
end
end
return table.freeze(Cleaner)
end
modules["backend/config/codec"] = function(...)
local import = ...
local Color = import("shared/color")
local Flags = import("backend/flags")
local Settings = import("backend/settings")
local Codec = {}
local function encodeValue(value)
if typeof(value) == "Color3" then
return Color.toHex(value)
end
return value
end
local function decodeValue(value, current)
local wanted = typeof(current)
if wanted == "Color3" then
return if type(value) == "string" then Color.fromHex(value) or current else current
elseif wanted == "number" then
return tonumber(value) or current
elseif wanted == "boolean" then
return value == true or value == "true"
elseif wanted == "string" then
return if type(value) == "string" then value else current
end
return current
end
function Codec.collect(flags, settings)
local saved = {}
for name, definition in flags.definitions do
if definition.save then
saved[name] = encodeValue(flags.values[name])
end
end
return { Flags = saved, OptionKeybinds = settings.binds }
end
function Codec.apply(data, flags, settings)
local saved = data.Flags
if type(saved) ~= "table" then
return false
end
for name, definition in flags.definitions do
local value = (saved )[name]
if definition.save and value ~= nil then
local current = if flags.values[name] ~= nil then flags.values[name] else definition.default
Flags.assign(flags, name, decodeValue(value, current))
end
end
local binds = data.OptionKeybinds
if type(binds) == "table" then
for id, key in binds  do
if type(key) == "string" then
Settings.setBind(settings, id, key)
end
end
end
return true
end
return table.freeze(Codec)
end
modules["backend/config"] = function(...)
local import = ...
local Base64 = import("shared/base64")
local Env = import("backend/env")
local Json = import("backend/json")
local Storage = import("backend/storage")
local Codec = import("backend/config/codec")
local NONE = "None"
local ONLY_THIS_GAME = "This Game"
local Config = {}
function Config.new(folder, subfolder, shareId)
return {
folder = folder,
directory = if subfolder and subfolder ~= "" then `{folder}/{subfolder}` else `{folder}/configs`,
prefix = `{shareId}:`,
gameFile = `{folder}/default_game_{game.PlaceId}.json`,
globalFile = `{folder}/default_global.json`,
importFile = `{folder}/import.txt`,
}
end
local function pathOf(store, name)
return `{store.directory}/{name}.json`
end
function Config.list(store)
local names = Storage.names(store.directory, ".json")
table.insert(names, 1, NONE)
return names
end
function Config.save(store, name, flags, settings)
local clean = string.sub(string.gsub(name, '[^%w%s_%-]', ""), 1, 32)
if string.match(clean, "^%s*$") or clean == NONE then
return "Type a name first"
end
local done = Json.write(pathOf(store, clean), Codec.collect(flags, settings))
return if done then `Saved {clean}` else "Could not save the config"
end
function Config.load(store, name, flags, settings)
if name == NONE or name == "" then
return "Pick a config first"
end
local data = Json.read(pathOf(store, name))
return if data and Codec.apply(data, flags, settings) then `Loaded {name}` else `Could not load {name}`
end
local function defaultIn(path)
local data = Json.read(path)
local name = if data then data.Config else nil
return if type(name) == "string" then name else nil
end
function Config.defaultName(store)
local own = defaultIn(store.gameFile)
if own then
return own, ONLY_THIS_GAME
end
return defaultIn(store.globalFile), "All Games"
end
function Config.setDefault(store, name, scope)
local isThisGame = scope == ONLY_THIS_GAME
if name == NONE or name == "" then
Storage.delete(store.gameFile)
if not isThisGame then
Storage.delete(store.globalFile)
end
elseif isThisGame then
Json.write(store.gameFile, { Config = name })
elseif Json.write(store.globalFile, { Config = name }) then
Storage.delete(store.gameFile)
end
end
function Config.delete(store, name)
if name == NONE or name == "" then
return "Pick a config first"
end
Storage.delete(pathOf(store, name))
for _, file in { store.gameFile, store.globalFile } do
if defaultIn(file) == name then
Storage.delete(file)
end
end
return `Deleted {name}`
end
function Config.copyCode(store, flags, settings)
local text = Json.encode(Codec.collect(flags, settings))
if not text then
return "Could not make a config code"
end
if not Env.setClipboard or not pcall(Env.setClipboard, store.prefix .. Base64.encode(text)) then
return "Your executor cannot do this"
end
return "Config code copied"
end
local function readCode(store, pasted)
local code = string.gsub(pasted, "[%s\"']", "")
code = string.gsub(code, "^[%w_%-]+:", "")
local text = Base64.decode(code)
return (if text then Json.decode(text) else nil) or Json.decode(pasted)
end
function Config.importCode(store, flags, settings, typed)
local pasted = typed
if not pasted and Env.getClipboard then
local ok, text = pcall(Env.getClipboard)
pasted = if ok then text else nil
end
pasted = pasted or Storage.read(store.importFile)
if not pasted or pasted == "" then
return `Paste the code into {store.importFile}`
end
local data = readCode(store, pasted)
return if data and Codec.apply(data, flags, settings) then "Config imported" else "That code did not work"
end
return table.freeze(Config)
end
modules["backend/context"] = function(...)
local import = ...
local Account = import("backend/account")
local Binds = import("backend/binds")
local Cleaner = import("backend/cleaner")
local Config = import("backend/config")
local Flags = import("backend/flags")
local Schema = import("backend/schema")
local Settings = import("backend/settings")
local Resolve = import("backend/context/resolve")
local Context = {}
function Context.new(given)
local options = Resolve.options(given)
return {
content = { popups = {} },
scope = Cleaner.new(),
options = options,
flags = Flags.new(),
settings = Settings.new(options.folder, options.keybind, options.scale),
schema = Schema.new(),
binds = Binds.new(options.isTyping),
config = Config.new(options.folder, options.configFolder, options.shareId),
account = Account.new(),
}
end
return table.freeze(Context)
end
modules["backend/context/resolve"] = function(...)
local import = ...
local Settings = import("backend/settings")
local KEY = "RightShift"
local LEAST_SCALE = 0.1
local Resolve = {}
local function clamped(value, default, least, most)
return math.clamp(value or default, least, most)
end
function Resolve.options(given)
local title = given.title
local joined = string.gsub(title, "%s+", "")
return {
title = title,
id = given.id or title,
version = given.version or "1.0.0",
folder = given.folder or `{string.lower(joined)}confs`,
configFolder = given.configFolder,
discord = given.discord or "",
announce = given.announce ~= false,
keybind = given.keybind or KEY,
width = clamped(given.width, 700, 360, 1400),
height = clamped(given.height, 460, 300, 900),
scale = math.max(given.scale or Settings.SCALE, LEAST_SCALE),
noSidebar = given.noSidebar == true,
topNav = given.noSidebar == true and given.topNav == true,
firstRunInvite = given.firstRunInvite == true,
welcome = given.welcome,
updateNotice = given.updateNotice,
thanks = given.thanks == true,
status = given.status,
isTyping = given.isTyping,
onUnload = given.onUnload,
onReload = given.onReload,
shareId = given.shareId or string.upper(joined),
}
end
return table.freeze(Resolve)
end
modules["backend/discord"] = function(...)
local import = ...
local Env = import("backend/env")
local Json = import("backend/json")
local FIRST_PORT, LAST_PORT = 6463, 6472
local http = Env.service("HttpService")
local Discord = {}
local function invite(body)
local request = Env.request
if not request then
return
end
for port = FIRST_PORT, LAST_PORT do
local ok, response = pcall(request, {
Url = `http://127.0.0.1:{port}/rpc?v=1`,
Method = "POST",
Headers = { ["Content-Type"] = "application/json", Origin = "https://discord.com" },
Body = body,
})
if ok and type(response) == "table" and response.StatusCode == 200 then
return
end
end
end
function Discord.join(url)
if Env.setClipboard then
pcall(Env.setClipboard, url)
end
local code = string.match(url, "discord%.gg/([%w%-_]+)") or string.match(url, "discord%.com/invite/([%w%-_]+)")
local body = if code then Json.encode({ cmd = "INVITE_BROWSER", args = { code = code }, nonce = http:GenerateGUID(false) }) else nil
if body then
task.spawn(invite, body)
end
end
return table.freeze(Discord)
end
modules["backend/env"] = function(...)
local globals = if getgenv then getgenv() else _G
local Env = {}
local function find(name)
local value = globals[name]
if value == nil then
value = (_G )[name]
end
return value
end
local function findAny(names)
for _, name in names do
local value = find(name)
if value ~= nil then
return value
end
end
return nil
end
local function findNested(root, field)
local parent = find(root)
return if type(parent) == "table" then parent[field] else nil
end
Env.globals = globals 
Env.readFile = (find("readfile")) 
Env.writeFile = (find("writefile")) 
Env.isFile = (find("isfile")) 
Env.isFolder = (find("isfolder")) 
Env.makeFolder = (find("makefolder")) 
Env.deleteFile = (find("delfile")) 
Env.listFiles = (find("listfiles")) 
Env.customAsset = (find("getcustomasset")) 
Env.request = (findAny({ "request", "http_request" }) or findNested("http", "request") or findNested("syn", "request")) 
Env.setClipboard = (findAny({ "setclipboard", "toclipboard" })) 
Env.getClipboard = (find("getclipboard")) 
Env.queueTeleport = (findAny({ "queue_on_teleport", "queueonteleport" }) or findNested("syn", "queue_on_teleport") or findNested("fluxus", "queue_on_teleport")) 
Env.hiddenGui = (findAny({ "gethui", "get_hidden_gui" })) 
Env.drawing = (find("Drawing")) 
Env.identify = (find("identifyexecutor")) 
local cloneReference = (find("cloneref")) 
function Env.service(name)
local service = (game ):GetService(name)
return if cloneReference then cloneReference(service) else service
end
local function has(name)
return find(name) ~= nil
end
function Env.canRun(needs)
for _, name in needs or {} do
if not has(name) then
return false
end
end
return true
end
return table.freeze(Env)
end
modules["backend/flags"] = function(...)
local import = ...
local Signal = import("backend/signal")
local Flags = {}
function Flags.new()
return { values = {}, definitions = {}, changed = Signal.new() }
end
function Flags.define(flags, name, default, save, onChange, limit)
flags.definitions[name] = { default = default, save = save, onChange = onChange, limit = limit }
if flags.values[name] == nil then
flags.values[name] = default
end
end
function Flags.get(flags, name)
return flags.values[name]
end
function Flags.assign(flags, name, value)
local definition = flags.definitions[name]
local limit = definition and definition.limit
local kept = value
if limit then
kept = limit(value)
end
if flags.values[name] == kept then
return false
end
flags.values[name] = kept
Signal.fire(flags.changed, name)
return true
end
function Flags.set(flags, name, value)
if not Flags.assign(flags, name, value) then
return
end
local definition = flags.definitions[name]
if definition and definition.onChange then
task.spawn(definition.onChange, flags.values[name])
end
end
return table.freeze(Flags)
end
modules["backend/fonts"] = function(...)
local NAMES = table.freeze({ "UI", "System", "Plex", "Monospace" })
local Fonts = {}
Fonts.names = NAMES
function Fonts.find(name)
return math.max((table.find(NAMES, name) or 1) - 1, 0)
end
return table.freeze(Fonts)
end
modules["backend/frames"] = function(...)
local import = ...
local Canvas = import("backend/canvas")
local Env = import("backend/env")
local Motion = import("backend/motion")










local Frames = {}
function Frames.new(scope, isVisible)
local workspace, input = Env.service("Workspace"), Env.service("UserInputService")
local function camera()
return workspace.CurrentCamera
end
local canvas = Canvas.new(scope, camera)
local frame = { camera = nil, mouse = Vector2.zero, viewport = Vector2.zero, delta = 0, now = 0, visible = false, canvas = canvas }
local hooks = {}
local isRunning = false
local isTouchOnly = input.TouchEnabled and not input.MouseEnabled
local function step(now, delta)
local current = camera()
frame.camera, frame.delta, frame.now, frame.visible = current, delta, now, isVisible()
frame.viewport = if current then current.ViewportSize else Vector2.zero
frame.mouse = if isTouchOnly and current then frame.viewport / 2 else input:GetMouseLocation()
for _, hook in hooks do
pcall(hook, frame)
end
canvas.finish()
end
return {
onFrame = function(hook)
table.insert(hooks, hook)
if not isRunning then
isRunning = true
Motion.loop(scope, step)
end
end,
}
end
return table.freeze(Frames)
end
modules["backend/freshstart"] = function(...)
local FreshStart = {}
function FreshStart.run() end
return table.freeze(FreshStart)
end
modules["backend/gameblock"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local actions = Env.service("ContextActionService")
local http = (Env.service("HttpService")) 
local ACTION = http:GenerateGUID(false)
local GameBlock = {}
function GameBlock.wheel(scope, surface)
local isBound = false
local function set(block)
if block == isBound then
return
end
isBound = block
if block then
actions:BindActionAtPriority(ACTION, function()
return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.MouseWheel)
else
actions:UnbindAction(ACTION)
end
end
Cleaner.add(scope, surface.MouseEnter:Connect(function()
set(true)
end))
Cleaner.add(scope, surface.MouseLeave:Connect(function()
set(false)
end))
Cleaner.add(scope, surface:GetPropertyChangedSignal("Visible"):Connect(function()
if not surface.Visible then
set(false)
end
end))
Cleaner.add(scope, function()
set(false)
end)
end
return table.freeze(GameBlock)
end
modules["backend/gamepad"] = function(...)

local Gamepad = {}
function Gamepad.start(_scope, _handlers)
end
function Gamepad.onNudge(_scope, _target, _nudge)
end
return table.freeze(Gamepad)
end
modules["backend/hidename"] = function(...)
local import = ...
local Env = import("backend/env")
local Layout = import("backend/hidename/layout")
local Mist = import("backend/hidename/mist")
local Overlay = import("backend/hidename/overlay")
local Text = import("backend/hidename/text")
local Tokens = import("backend/hidename/tokens")
local Track = import("backend/hidename/track")
local players = Env.service("Players")
local REFRESH_EVERY = 1.5
local BATCH = 150
local HideName = {}
local Methods = {
layout = Layout.fill,
sync = Overlay.sync,
holder = Overlay.holder,
style = Overlay.style,
place = Overlay.place,
attach = Track.attach,
release = Track.release,
track = Track.track,
}
Methods.__index = Methods
function HideName.new(read)
return setmetatable({
Read = read,
On = false,
Everyone = false,
Remove = false,
Custom = "",
Style = "Blur",
Generation = 0,
Signature = "",
CheckedAt = 0,
Tokens = {} ,
Originals = (setmetatable({}, { __mode = "k" })) ,
Masked = (setmetatable({}, { __mode = "k" })) ,
Flipped = (setmetatable({}, { __mode = "k" })) ,
Links = (setmetatable({}, { __mode = "k" })) ,
States = (setmetatable({}, { __mode = "k" })) ,
Measures = {} ,
MeasureCount = 0,
Roots = {} ,
}, Methods)
end
local function textual(item)
return item:IsA("TextLabel") or item:IsA("TextButton")
end
function Methods.unflip(self, item)
local before = self.Flipped[item]
if before ~= nil then
self.Flipped[item] = nil
pcall(function()
item.RichText = before
end)
end
end
function Methods.refresh(self, item, force)
local ok, current = pcall(function()
return item.Text
end)
if not ok or type(current) ~= "string" then
return
end
local prior = self.Masked[item]
if prior ~= nil and prior == current then
if not force or self.Originals[item] == nil then
return
end
current = self.Originals[item]
end
local rich = false
pcall(function()
rich = item.RichText == true
end)
if self.Flipped[item] ~= nil then
rich = self.Flipped[item] == true
end
local masked, changed, needsRich, spans = Text.mask(current, self.Tokens, self.Custom, self.Remove, rich)
if changed then
self:release(item)
self.Originals[item] = current
self.Masked[item] = masked
pcall(function()
if needsRich and self.Flipped[item] == nil then
self.Flipped[item] = false
item.RichText = true
elseif not needsRich then
self:unflip(item)
end
item.Text = masked
end)
if #spans > 0 then
self:track(item, current, spans, rich)
end
else
self:release(item)
self.Originals[item] = nil
self.Masked[item] = nil
self:unflip(item)
if prior ~= nil then
pcall(function()
if item.Text == prior then
item.Text = current
end
end)
end
end
end
function Methods.watch(self, item)
if self.Links[item] or not textual(item) then
return
end
self.Links[item] = item:GetPropertyChangedSignal("Text"):Connect(function()
if self.On then
self:refresh(item)
end
end)
self:refresh(item)
end
function Methods.cover(self, root)
if not root then
return
end
local link = root.DescendantAdded:Connect(function(item)
if self.On and textual(item) then
self:watch(item)
end
end)
self.Roots[#self.Roots + 1] = link
local ok, list = pcall(function()
return root:GetDescendants()
end)
local generation, found = self.Generation, 0
for _, item in if ok then list else {} do
if textual(item) then
self:watch(item)
found += 1
if found % BATCH == 0 then
task.wait()
if self.Generation ~= generation then
return
end
end
end
end
end
function Methods.enable(self)
if not players.LocalPlayer then
return
end
local tokens, signature = Tokens.gather(self.Everyone)
self.Tokens = tokens
self.Signature = signature
self.On = true
self.Generation += 1
local generation = self.Generation
local roots = { players.LocalPlayer:FindFirstChildOfClass("PlayerGui"), Env.service("CoreGui"), workspace }
local hidden = Env.hiddenGui
if hidden then
local ok, found = pcall(hidden)
if ok then
table.insert(roots, found)
end
end
task.spawn(function()
for _, root in roots do
if self.Generation ~= generation then
return
end
self:cover(root)
end
end)
end
function Methods.disable(self)
self.On = false
self.Generation += 1
for _, link in self.Roots do
pcall(link.Disconnect, link)
end
table.clear(self.Roots)
for item, link in self.Links do
pcall(link.Disconnect, link)
self:release(item)
local original = self.Originals[item]
if original ~= nil and item.Parent ~= nil then
pcall(function()
if item.Text == self.Masked[item] then
self:unflip(item)
item.Text = original
end
end)
end
end
for item in self.States do
self:release(item)
end
table.clear(self.Links)
table.clear(self.Originals)
table.clear(self.Masked)
table.clear(self.Flipped)
Mist.release()
table.clear(self.Measures)
self.MeasureCount = 0
end
function Methods.step(self, now)
local want = self.Read("HideName") == true
if not want and not self.On then
return
end
local everyone = self.Read("HideEveryone") == true
local remove = self.Read("HideRemove") == true
local custom = self.Read("HideText")
if type(custom) ~= "string" then
custom = ""
end
local style = self.Read("HideStyle")
if want ~= self.On then
self.Everyone, self.Remove, self.Custom, self.Style = everyone, remove, custom, style
if want then
self:enable()
else
self:disable()
end
return
end
if everyone ~= self.Everyone or remove ~= self.Remove or custom ~= self.Custom or style ~= self.Style then
self:disable()
self.Everyone, self.Remove, self.Custom, self.Style = everyone, remove, custom, style
self:enable()
return
end
if everyone and now - self.CheckedAt >= REFRESH_EVERY then
self.CheckedAt = now
local tokens, signature = Tokens.gather(true)
if signature ~= self.Signature then
self.Tokens = tokens
self.Signature = signature
for item in self.Links do
self:refresh(item, true)
end
end
end
end
function Methods.shutdown(self)
if self.On then
self:disable()
end
end
return table.freeze(HideName)
end
modules["backend/hidename/layout"] = function(...)
local REF = 100
local DRIFT = 0.02
local Layout = {}
Layout.ref = REF
local function padding(item, box)
local pad = item:FindFirstChildOfClass("UIPadding")
if not pad then
return 0, 0, 0, 0
end
return pad.PaddingLeft.Scale * box.X + pad.PaddingLeft.Offset,
pad.PaddingTop.Scale * box.Y + pad.PaddingTop.Offset,
pad.PaddingRight.Scale * box.X + pad.PaddingRight.Offset,
pad.PaddingBottom.Scale * box.Y + pad.PaddingBottom.Offset
end
local function wrapLine(widths, text, limit)
local rows = {}
local from = 1
local fallback = nil
local stops = {}
for position in string.gmatch(text, "() ") do
stops[#stops + 1] = position 
end
stops[#stops + 1] = #text + 1
for _, stop in stops do
local reach = (widths[stop] or 0) - (widths[from] or 0)
if reach > limit + 0.5 and fallback and fallback >= from then
rows[#rows + 1] = { from, fallback - 1 }
from = fallback + 1
end
fallback = stop
end
rows[#rows + 1] = { from, #text }
return rows
end
function Layout.fill(self, item, state)
local box = item.AbsoluteSize
local bounds = item.TextBounds
state.BoxX, state.BoxY, state.BoundX, state.BoundY = box.X, box.Y, bounds.X, bounds.Y
table.clear(state.Pieces)
state.Valid = false
if box.X <= 0 or box.Y <= 0 or bounds.X <= 0 or bounds.Y <= 0 then
return false
end
local left, top, right, bottom = padding(item, box)
local innerW, innerH = box.X - left - right, box.Y - top - bottom
local spacing = 1
pcall(function()
spacing = item.LineHeight
end)
local wrapped = item.TextWrapped == true
local rows = {}
local function build(size)
table.clear(rows)
local factor = size / REF
for index, line in state.Lines do
local widths = state.Widths[index]
local count = #line + 1
if wrapped and (widths[count] or 0) * factor > innerW + 0.5 then
for _, row in wrapLine(widths, line, innerW / factor) do
rows[#rows + 1] = { index, row[1], row[2] }
end
else
rows[#rows + 1] = { index, 1, #line }
end
end
return #rows
end
local size = bounds.Y
if #state.Lines == 1 and build(bounds.Y) == 1 then
size = bounds.Y
elseif item.TextScaled then
local found = false
for count = #state.Lines, 12 do
local guess = bounds.Y / (1 + (count - 1) * spacing)
if build(guess) == count then
size, found = guess, true
break
end
end
if not found then
size = bounds.Y / (1 + (#state.Lines - 1) * spacing)
build(size)
end
else
size = item.TextSize
build(size)
end
local factor = size / REF
if #rows == 1 then
local row = rows[1]
local widths = state.Widths[row[1]]
local reach = (widths[row[3] + 1] or 0) - (widths[row[2]] or 0)
if reach > 0 then
factor = bounds.X / reach
end
end
local vertical = item.TextYAlignment
local blockTop = if vertical == Enum.TextYAlignment.Center then top + (innerH - bounds.Y) / 2 elseif vertical == Enum.TextYAlignment.Bottom then top + innerH - bounds.Y else top
local align = item.TextXAlignment
for rowIndex, row in rows do
local index, from, to = row[1], row[2], row[3]
local widths = state.Widths[index]
local reach = ((widths[to + 1] or 0) - (widths[from] or 0)) * factor
local startX = if align == Enum.TextXAlignment.Center then left + (innerW - reach) / 2 elseif align == Enum.TextXAlignment.Right then left + innerW - reach else left
local rowTop = blockTop + (rowIndex - 1) * size * spacing
for _, part in state.Parts do
if part.Line == index then
local lo, hi = math.max(part.From, from), math.min(part.To, to)
if hi >= lo and widths[lo] and widths[hi + 1] then
local line = state.Lines[index]
local text = string.sub(line, lo, hi)
state.Pieces[#state.Pieces + 1] = {
Key = index .. ":" .. lo .. ":" .. hi,
Line = index,
From = lo,
To = hi,
Text = text,
X = startX + (widths[lo] - widths[from]) * factor,
W = (widths[hi + 1] - widths[lo]) * factor,
Y = rowTop,
S = size,
F = factor * REF,
}
end
end
end
end
state.Valid = #state.Pieces > 0
return state.Valid
end
function Layout.proportional(item, state)
local box = item.AbsoluteSize
local bounds = item.TextBounds
if box.X == state.BoxX and box.Y == state.BoxY and bounds.X == state.BoundX and bounds.Y == state.BoundY then
return 1, 1
end
if not state.Valid or state.BoxX <= 0 or state.BoxY <= 0 or state.BoundX <= 0 or state.BoundY <= 0 then
return nil, nil
end
local rx, ry = box.X / state.BoxX, box.Y / state.BoxY
if math.abs(rx - ry) > DRIFT * rx then
return nil, nil
end
if math.abs(bounds.X / state.BoundX - rx) > DRIFT * rx or math.abs(bounds.Y / state.BoundY - ry) > DRIFT * ry then
return nil, nil
end
return rx, ry
end
function Layout.fontKey(face, italic)
local key = "?"
pcall(function()
key = face.Family .. "|" .. face.Weight.Name .. "|" .. face.Style.Name
end)
return key .. "|" .. tostring(italic)
end
return table.freeze(Layout)
end
modules["backend/hidename/mist"] = function(...)
local import = ...
local Env = import("backend/env")
local SCALE = 3
local LINE = 17
local SIDE, EDGE = 6, 5
local WIDTHS = { 30, 50, 74, 100, 140 }
local SIGMA = LINE * 0.14 * SCALE
local GAIN, MOST = 1.15, 0.85
local made = {}
local images = {}
local Mist = {}
Mist.line = LINE
Mist.side = SIDE
Mist.edge = EDGE
local function letters(width, canvas, height)
local random = Random.new(width)
local ink = table.create(canvas * height, 0)
local at = SIDE * SCALE
while at < (width + SIDE) * SCALE do
local across = random:NextInteger(6, 9) * SCALE
local rise = if random:NextNumber() < 0.3 then LINE * 0.12 else LINE * 0.34
for row = math.floor((EDGE + rise) * SCALE), math.floor((EDGE + LINE * 0.8) * SCALE) do
for column = at + SCALE, math.min(at + across - SCALE, canvas - 1) do
ink[row * canvas + column + 1] = 0.55 + random:NextNumber() * 0.45
end
end
at += across
end
return ink
end
local function soften(source, length, lines, step, stride)
local radius = math.ceil(SIGMA * 2.5)
local kernel = {}
local sum = 0
for offset = -radius, radius do
local weight = math.exp(-offset * offset / (2 * SIGMA * SIGMA))
kernel[offset + radius + 1] = weight
sum += weight
end
local out = table.create(length * lines, 0)
for line = 0, lines - 1 do
for place = 0, length - 1 do
local value = 0
for offset = math.max(-radius, -place), math.min(radius, length - 1 - place) do
value += source[line * stride + (place + offset) * step + 1] * kernel[offset + radius + 1]
end
out[line * stride + place * step + 1] = value / sum
end
end
return out
end
local function bake(width)
local canvas, height = (width + SIDE * 2) * SCALE, (LINE + EDGE * 2) * SCALE
local ink = soften(soften(letters(width, canvas, height), canvas, height, 1, canvas), height, canvas, canvas, 1)
local pixels = buffer.create(canvas * height * 4)
buffer.fill(pixels, 0, 255)
for index = 1, canvas * height do
buffer.writeu8(pixels, (index - 1) * 4 + 3, math.floor(math.clamp(ink[index] * GAIN, 0, MOST) * 255))
end
local size = Vector2.new(canvas, height)
local image = ((Env.service("AssetService")) ):CreateEditableImage({ Size = size })
image:WritePixelsBuffer(Vector2.zero, size, pixels)
table.insert(images, image)
return Content.fromObject(image)
end
function Mist.get(width)
local best = WIDTHS[1]
for _, candidate in WIDTHS do
if math.abs(math.log(candidate / math.max(width, 1))) < math.abs(math.log(best / math.max(width, 1))) then
best = candidate
end
end
local found = made[best]
if found == nil then
local ok, content = pcall(bake, best)
found = if ok then content else false
made[best] = found
end
return found or nil
end
function Mist.release()
for _, image in images do
pcall(image.Destroy, image)
end
table.clear(images)
table.clear(made)
end
return table.freeze(Mist)
end
modules["backend/hidename/names"] = function(...)
local import = ...
local Env = import("backend/env")
local http = (Env.service("HttpService")) 
local Names = {}
Names.overlay = http:GenerateGUID(false)
return table.freeze(Names)
end
modules["backend/hidename/overlay"] = function(...)
local import = ...
local Layout = import("backend/hidename/layout")
local Mist = import("backend/hidename/mist")
local Names = import("backend/hidename/names")
local BLOCK_TOP, BLOCK_HEIGHT = 0.2, 0.68
local Overlay = {}
local function create(class)
local made = Instance.new(class)
made.Name = Names.overlay
made.BorderSizePixel = 0
pcall(function()
made.Active = false
made.Interactable = false
end)
return made
end
local function cover(isBlock, piece)
local content = if isBlock then nil else Mist.get(piece.W / piece.S * Mist.line)
if not content then
return create("Frame")
end
local label = create("ImageLabel")
label.BackgroundTransparency = 1
label.ScaleType = Enum.ScaleType.Stretch
label.ImageContent = content
return label
end
local function fit(overlay, piece, box)
local x, y, width, height = piece.X, piece.Y + piece.S * BLOCK_TOP, piece.W, piece.S * BLOCK_HEIGHT
if overlay:IsA("ImageLabel") then
local side, edge = piece.S * Mist.side / Mist.line, piece.S * Mist.edge / Mist.line
x, y, width, height = piece.X - side, piece.Y - edge, piece.W + side * 2, piece.S + edge * 2
end
overlay.Position = UDim2.fromScale(x / box.X, y / box.Y)
overlay.Size = UDim2.fromScale(width / box.X, height / box.Y)
end
function Overlay.hostOf(item)
local root = item:FindFirstAncestorWhichIsA("LayerCollector")
local highest = nil
local node = item
while node and node ~= root do
if node:IsA("GuiObject") and node.AutomaticSize ~= Enum.AutomaticSize.None then
highest = node
end
node = node.Parent
end
local host = if highest then highest.Parent else item
while host and host ~= root and (not host:IsA("GuiObject") or host:FindFirstChildWhichIsA("UIGridStyleLayout") ~= nil) do
host = host.Parent
end
return host or root
end
function Overlay.scaleOf(host)
local scale = 1
local node = host
while node and not node:IsA("LayerCollector") do
local found = node:FindFirstChildWhichIsA("UIScale")
if found and found.Scale > 0 then
scale *= found.Scale
end
node = node.Parent
end
return scale
end
function Overlay.sync(self, item, state)
local holder = state.Holder
local host = state.Host
if not holder or not host or host == item or holder.Parent ~= host then
return
end
local scale = state.HostScale or 1
local shift = item.AbsolutePosition - host.AbsolutePosition
if host:IsA("ScrollingFrame") then
shift += host.CanvasPosition * scale
end
local box = item.AbsoluteSize
local area = host.AbsoluteSize / scale
local x, y = shift.X / scale, shift.Y / scale
local w, h = box.X / scale, box.Y / scale
local wx, wy, ww, wh = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
local function part(rest, span)
return if span > 0 then rest / span else 0
end
holder.Position = UDim2.new(part(x - wx, area.X), wx, part(y - wy, area.Y), wy)
holder.Size = UDim2.new(part(w - ww, area.X), ww, part(h - wh, area.Y), wh)
local visible = true
local node = item
while node and node ~= host do
if node:IsA("GuiObject") and not node.Visible then
visible = false
break
end
node = node.Parent
end
if visible then
local middle = item.AbsolutePosition + box / 2
for _, clip in state.Clips do
if clip:IsDescendantOf(host) then
local at = clip.AbsolutePosition
local size = clip.AbsoluteSize
if middle.X < at.X or middle.Y < at.Y or middle.X > at.X + size.X or middle.Y > at.Y + size.Y then
visible = false
break
end
end
end
end
holder.Visible = visible
end
function Overlay.holder(self, item, state)
local host = state.Host or item
local holder = state.Holder
if holder and holder.Parent == host then
return holder
end
holder = Instance.new("Frame")
holder.Name = Names.overlay
holder.BackgroundTransparency = 1
holder.BorderSizePixel = 0
holder.ClipsDescendants = false
holder.Position = UDim2.fromScale(0, 0)
holder.Size = UDim2.fromScale(1, 1)
holder.ZIndex = item.ZIndex
pcall(function()
holder.Active = false
holder.Interactable = false
end)
holder.Parent = host
state.Holder = holder
self:sync(item, state)
return holder
end
function Overlay.style(self, item, state)
if state.Dead then
return
end
local color = item.TextColor3
local fade = item.TextTransparency
local layer = item.ZIndex
if state.Holder then
state.Holder.ZIndex = layer
end
for _, overlay in state.Overlays do
overlay.ZIndex = layer
if overlay:IsA("ImageLabel") then
overlay.ImageColor3 = color
overlay.ImageTransparency = fade
else
overlay.BackgroundColor3 = color
overlay.BackgroundTransparency = fade
end
end
end
function Overlay.place(self, item, state)
if state.Dead then
return
end
if Layout.proportional(item, state) and next(state.Overlays) ~= nil then
if state.Host ~= item then
self:sync(item, state)
end
return
end
self:layout(item, state)
local box = Vector2.new(state.BoxX, state.BoxY)
local used = {}
if box.X > 0 and box.Y > 0 then
for _, piece in state.Pieces do
local overlay = state.Overlays[piece.Key]
if not overlay then
overlay = cover(self.Style == "Block", piece)
for _, child in item:GetChildren() do
if child:IsA("UIGradient") then
child:Clone().Parent = overlay
end
end
overlay.Parent = self:holder(item, state)
state.Overlays[piece.Key] = overlay
end
used[piece.Key] = true
overlay.Visible = true
fit(overlay, piece, box)
end
end
for key, overlay in state.Overlays do
if not used[key] then
overlay.Visible = false
end
end
self:sync(item, state)
self:style(item, state)
end
return table.freeze(Overlay)
end
modules["backend/hidename/text"] = function(...)
local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = "\"", apos = "'" }
local Text = {}
local function escape(text)
text = string.gsub(text, "&", "&amp;")
text = string.gsub(text, "<", "&lt;")
text = string.gsub(text, ">", "&gt;")
text = string.gsub(text, "\"", "&quot;")
text = string.gsub(text, "'", "&apos;")
return text
end
function Text.plainOf(text, rich)
local map = {}
if not rich then
for index = 1, #text + 1 do
map[index] = index
end
return text, map
end
local out = {}
local size = 0
local at = 1
while at <= #text do
map[at] = size + 1
local char = string.sub(text, at, at)
if char == "<" then
local close = string.find(text, ">", at, true)
if close then
for index = at + 1, close do
map[index] = size + 1
end
at = close + 1
continue
end
elseif char == "&" then
local name, stop = string.match(text, "^&(%a+);()", at)
if name and stop and ENTITIES[name] then
size += 1
out[size] = ENTITIES[name]
for index = at + 1, (stop ) - 1 do
map[index] = size
end
at = stop 
continue
end
end
size += 1
out[size] = char
at += 1
end
map[#text + 1] = size + 1
return table.concat(out), map
end
function Text.mask(text, tokens, custom, remove, rich)
local lowered = string.lower(text)
local soft = custom == "" and not remove
local parts = {}
local spans = {}
local at = 1
local changed = false
local function plain(piece)
if soft and not rich then
return escape(piece)
end
return piece
end
while at <= #text do
local first = nil
local last = 0
for _, token in tokens do
local s, e = string.find(lowered, token, at, true)
if s and e and (first == nil or s < first or (s == first and e > last)) then
first, last = s, e
end
end
if first == nil then
break
end
if custom == "" then
if string.sub(lowered, last + 1, last + 2) == "'s" then
last += 2
elseif string.sub(text, last + 1, last + 4) == "’s" then
last += 4
elseif rich and string.sub(lowered, last + 1, last + 7) == "&apos;s" then
last += 7
end
end
parts[#parts + 1] = plain(string.sub(text, at, first - 1))
if custom ~= "" then
parts[#parts + 1] = if rich then escape(custom) else custom
elseif remove then
parts[#parts + 1] = ""
else
local piece = string.sub(text, first, last)
parts[#parts + 1] = "<font transparency=\"1\">" .. (if rich then piece else escape(piece)) .. "</font>"
spans[#spans + 1] = { first, last }
end
at = last + 1
changed = true
end
if not changed then
return text, false, false, spans
end
parts[#parts + 1] = plain(string.sub(text, at))
return table.concat(parts), true, soft and not rich, spans
end
function Text.starts(text)
local list = {}
local ok = pcall(function()
for position in utf8.codes(text) do
list[#list + 1] = position
end
end)
if not ok then
table.clear(list)
for index = 1, #text do
list[index] = index
end
end
return list
end
return table.freeze(Text)
end
modules["backend/hidename/tokens"] = function(...)
local import = ...
local Env = import("backend/env")
local players = Env.service("Players")
local MIN_TOKEN = 3
local Tokens = {}
function Tokens.gather(everyone)
local seen = {}
local tokens = {}
local function add(value)
if type(value) ~= "string" then
return
end
local lowered = string.lower(value)
if #lowered < MIN_TOKEN or lowered == "invischaracter" or seen[lowered] then
return
end
seen[lowered] = true
tokens[#tokens + 1] = lowered
end
local me = players.LocalPlayer
if me then
add(me.Name)
add(me.DisplayName)
end
if everyone then
for _, other in players:GetPlayers() do
add(other.Name)
add(other.DisplayName)
end
local folder = workspace:FindFirstChild("Characters")
if folder then
for _, model in folder:GetChildren() do
if model:IsA("Model") then
add(model.Name)
add(model:GetAttribute("PresetPlayer"))
end
end
end
end
table.sort(tokens)
return tokens, table.concat(tokens, "|")
end
return table.freeze(Tokens)
end
modules["backend/hidename/track"] = function(...)
local import = ...
local Env = import("backend/env")
local Layout = import("backend/hidename/layout")
local Overlay = import("backend/hidename/overlay")
local Text = import("backend/hidename/text")
local textService = Env.service("TextService")
local WIDE = 100000
local MEASURE_CAP = 4000
local Track = {}
function Track.attach(self, item, state)
if not self:layout(item, state) then
state.Links[#state.Links + 1] = item:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
if not state.Dead and not state.Valid and self:layout(item, state) then
self:attach(item, state)
end
end)
return
end
for _, link in state.Links do
pcall(link.Disconnect, link)
end
table.clear(state.Links)
table.clear(state.Clips)
local host = Overlay.hostOf(item)
state.Host = host
state.HostScale = Overlay.scaleOf(host)
local root = item:FindFirstAncestorWhichIsA("LayerCollector")
local node = item.Parent
while node and node ~= root do
if node:IsA("GuiObject") and node.ClipsDescendants then
state.Clips[#state.Clips + 1] = node
end
node = node.Parent
end
local links = state.Links
links[#links + 1] = item:GetPropertyChangedSignal("FontFace"):Connect(function()
if not state.Dead and self.On then
self:refresh(item, true)
end
end)
local function update()
self:place(item, state)
end
local function restyle()
self:style(item, state)
end
for _, name in { "AbsoluteSize", "TextBounds", "TextXAlignment", "TextYAlignment" } do
links[#links + 1] = item:GetPropertyChangedSignal(name):Connect(update)
end
for _, name in { "TextColor3", "TextTransparency", "ZIndex" } do
links[#links + 1] = item:GetPropertyChangedSignal(name):Connect(restyle)
end
if host ~= item then
local function follow()
self:sync(item, state)
end
links[#links + 1] = item:GetPropertyChangedSignal("AbsolutePosition"):Connect(follow)
local walk = item
while walk and walk ~= host do
if walk:IsA("GuiObject") then
links[#links + 1] = walk:GetPropertyChangedSignal("Visible"):Connect(follow)
end
walk = walk.Parent
end
end
self:place(item, state)
end
function Track.release(self, item)
local state = self.States[item]
if not state then
return
end
self.States[item] = nil
state.Dead = true
for _, link in state.Links do
pcall(link.Disconnect, link)
end
table.clear(state.Links)
for _, overlay in state.Overlays do
pcall(overlay.Destroy, overlay)
end
table.clear(state.Overlays)
if state.Holder then
pcall(state.Holder.Destroy, state.Holder)
state.Holder = nil
end
end
function Track.track(self, item, text, spans, rich)
self:release(item)
local plain, map = Text.plainOf(text, rich)
local lines = {}
local offsets = {}
local at = 1
while true do
local stop = string.find(plain, "\n", at, true)
lines[#lines + 1] = string.sub(plain, at, (stop or #plain + 1) - 1)
offsets[#offsets + 1] = at
if not stop then
break
end
at = stop + 1
end
local parts = {}
for _, span in spans do
local a = map[span[1]]
local b = map[span[2] + 1] - 1
for index, line in lines do
local base = offsets[index]
local lo, hi = math.max(a, base), math.min(b, base + #line - 1)
if hi >= lo then
parts[#parts + 1] = { Line = index, From = lo - base + 1, To = hi - base + 1 }
end
end
end
if #parts == 0 then
return
end
local state = {
Lines = lines,
Parts = parts,
Widths = {},
Pieces = {},
Links = {},
Overlays = {},
Clips = {},
Dead = false,
Valid = false,
BoxX = 0,
BoxY = 0,
BoundX = 0,
BoundY = 0,
}
self.States[item] = state
local measures = self.Measures
task.spawn(function()
local ok = pcall(function()
local face = item.FontFace
local prefix = Layout.fontKey(face, false) .. "|"
local params = nil
local function size(value)
local key = prefix .. value
local known = measures[key]
if known then
return known
end
if not params then
params = Instance.new("GetTextBoundsParams")
params.Font = face
params.Size = Layout.ref
params.Width = WIDE
end
params.Text = value
local width = textService:GetTextBoundsAsync(params).X
if self.MeasureCount >= MEASURE_CAP then
table.clear(measures)
self.MeasureCount = 0
end
measures[key] = width
self.MeasureCount += 1
return width
end
local bar = size("|")
local wrapped = item.TextWrapped == true
for index, line in lines do
local want = { [1] = true, [#line + 1] = true }
for _, part in parts do
if part.Line == index then
for _, position in Text.starts(string.sub(line, part.From, part.To)) do
want[part.From + position - 1] = true
end
want[part.To + 1] = true
end
end
if wrapped then
for position in string.gmatch(line, "() ") do
want[position ] = true
want[(position ) + 1] = true
end
end
local widths = {}
for position in want do
if state.Dead then
return
end
widths[position] = if position <= 1 then 0 else size(string.sub(line, 1, position - 1) .. "|") - bar
end
state.Widths[index] = widths
end
end)
if ok and not state.Dead and self.On and self.States[item] == state and item.Parent ~= nil then
self:attach(item, state)
end
end)
end
return table.freeze(Track)
end
modules["backend/instances"] = function(...)
local import = ...
local Env = import("backend/env")
local KEY = "OkloUIRunning"
local Instances = {}
local function running()
local held = Env.globals[KEY]
if type(held) ~= "table" then
held = {}
Env.globals[KEY] = held
end
return held
end
function Instances.claim(id, destroy)
local all = running()
local previous = all[id]
if previous then
pcall(previous)
end
all[id] = destroy
return function()
if all[id] == destroy then
all[id] = nil 
end
end
end
return table.freeze(Instances)
end
modules["backend/json"] = function(...)
local import = ...
local Env = import("backend/env")
local Storage = import("backend/storage")
local http = Env.service("HttpService")
local Json = {}
function Json.encode(value)
local ok, text = pcall(http.JSONEncode, http, value)
return if ok then text else nil
end
function Json.decode(text)
local ok, value = pcall(http.JSONDecode, http, text)
return if ok and type(value) == "table" then value else nil
end
function Json.read(path)
local text = Storage.read(path)
return if text then Json.decode(text) else nil
end
function Json.write(path, value)
local text = Json.encode(value)
return text ~= nil and Storage.write(path, text)
end
return table.freeze(Json)
end
modules["backend/keys"] = function(...)
local ALIASES = {
mousebutton2 = "MouseButton2",
mouse2 = "MouseButton2",
rmb = "MouseButton2",
mousebutton3 = "MouseButton3",
mouse3 = "MouseButton3",
mmb = "MouseButton3",
lshift = "LeftShift",
rshift = "RightShift",
lctrl = "LeftControl",
rctrl = "RightControl",
leftctrl = "LeftControl",
rightctrl = "RightControl",
lalt = "LeftAlt",
ralt = "RightAlt",
enter = "Return",
}
local SHORT = {
LeftShift = "LShift",
RightShift = "RShift",
LeftControl = "LCtrl",
RightControl = "RCtrl",
LeftAlt = "LAlt",
RightAlt = "RAlt",
MouseButton2 = "M2",
MouseButton3 = "M3",
ButtonA = "Pad A",
ButtonB = "Pad B",
ButtonX = "Pad X",
ButtonY = "Pad Y",
ButtonL1 = "LB",
ButtonR1 = "RB",
ButtonL2 = "LT",
ButtonR2 = "RT",
ButtonL3 = "LS",
ButtonR3 = "RS",
ButtonSelect = "Back",
ButtonStart = "Start",
DPadUp = "Up",
DPadDown = "Down",
DPadLeft = "Left",
DPadRight = "Right",
Zero = "0",
One = "1",
Two = "2",
Three = "3",
Four = "4",
Five = "5",
Six = "6",
Seven = "7",
Eight = "8",
Nine = "9",
PageUp = "PgUp",
PageDown = "PgDn",
Backquote = "`",
}
local Keys = {}
function Keys.normalize(key)
return ALIASES[string.lower(key)] or key
end
function Keys.short(key)
return SHORT[key] or key
end
local IGNORED_GAMEPAD = {
[Enum.KeyCode.Unknown] = true,
[Enum.KeyCode.Thumbstick1] = true,
[Enum.KeyCode.Thumbstick2] = true,
}
function Keys.nameOf(input)
if Keys.isGamepad(input) then
local code = input.KeyCode
return if IGNORED_GAMEPAD[code] then nil else code.Name
end
local kind = input.UserInputType
if kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.MouseButton3 then
return kind.Name
end
local code = input.KeyCode
return if code == Enum.KeyCode.Unknown then nil else code.Name
end
function Keys.isGamepad(input)
return string.sub(input.UserInputType.Name, 1, 7) == "Gamepad"
end
return table.freeze(Keys)
end
modules["backend/live"] = function(...)
local import = ...
local Env = import("backend/env")
local players = Env.service("Players")
local stats = Env.service("Stats")
local startedAt = os.clock()
local executor = nil
local ping, pingedAt = 0, -math.huge
local Live = {}
Live.every = 1
function Live.player()
return players.LocalPlayer
end
local function measure()
local ok, value = pcall(function()
return stats.Network.ServerStatsItem["Data Ping"]:GetValue()
end)
return math.floor((if ok then value else players.LocalPlayer:GetNetworkPing() * 2000) + 0.5)
end
function Live.ping()
local now = os.clock()
if now - pingedAt >= Live.every then
ping, pingedAt = measure(), now
end
return ping
end
function Live.players()
return `{#players:GetPlayers()} / {players.MaxPlayers}`
end
function Live.session()
return os.clock() - startedAt
end
function Live.executor()
local known = executor
if known then
return known
end
local name = "Unknown"
local identify = Env.identify
if identify then
local ok, found = pcall(identify)
if ok and type(found) == "string" and found ~= "" then
name = found
end
end
executor = name
return name
end
function Live.features(schema, flags)
local on, total = 0, 0
for id, control in schema.controls do
if control.kind == "toggle" and id == control.flag then
total += 1
if flags.values[id] == true then
on += 1
end
end
end
return on, total
end
return table.freeze(Live)
end
modules["backend/motion/curves"] = function(...)
local SAMPLES = 128
local floor, cos, pi = math.floor, math.cos, math.pi
local readValue, writeValue = buffer.readf32, buffer.writef32
local function axis(t, first, second)
local inverse = 1 - t
return 3 * inverse * inverse * t * first + 3 * inverse * t * t * second + t * t * t
end
local function bezier(x1, y1, x2, y2)
return function(x)
local low, high = 0, 1
for _ = 1, 24 do
local middle = (low + high) / 2
if axis(middle, x1, x2) < x then
low = middle
else
high = middle
end
end
return axis((low + high) / 2, y1, y2)
end
end
local shapes = {
css = bezier(0.25, 0.1, 0.25, 1),
ease = bezier(0.2, 0.8, 0.2, 1),
glide = bezier(0.3, 1.25, 0.4, 1),
silky = bezier(0.22, 1.08, 0.36, 1),
flow = bezier(0.62, 0, 0.18, 1),
recoil = bezier(0.45, 0.05, 0.25, 1.18),
expoOut = function(t)
return if t >= 1 then 1 else 1 - 2 ^ (-10 * t)
end,
expoIn = function(t)
return if t <= 0 then 0 else 2 ^ (10 * (t - 1))
end,
powerIn = function(t)
return t * t * t
end,
powerInSoft = function(t)
return t * t
end,
sine = function(t)
return 0.5 - 0.5 * cos(pi * t)
end,
linear = function(t)
return t
end,
}
local tables = {}
for name, shape in shapes do
local samples = buffer.create((SAMPLES + 1) * 4)
for i = 0, SAMPLES do
writeValue(samples, i * 4, shape(i / SAMPLES))
end
tables[name] = samples
end
local Curves = {}
function Curves.sample(name, t)
local samples = tables[name]
local at = t * SAMPLES
local index = floor(at)
if index >= SAMPLES then
return readValue(samples, SAMPLES * 4)
end
local first = readValue(samples, index * 4)
return first + (readValue(samples, index * 4 + 4) - first) * (at - index)
end
return table.freeze(Curves)
end
modules["backend/motion"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Curves = import("backend/motion/curves")
local Env = import("backend/env")
local CALM_LIMIT = 0.12
local clock = os.clock
local exp, abs, min = math.exp, math.abs, math.min
local sample = Curves.sample

local runService = Env.service("RunService")
local running = {}
local loops = {}
local connection = nil
local isCalm = false
local Motion = {}
local function drop(index)
local last = #running
running[index] = running[last]
running[last] = nil
end
local function finish(tween, done)
local stamp = tween.stamp
task.defer(function()
if tween.stamp == stamp then
done()
end
end)
end
local function stepTweens(now)
local i = 1
while i <= #running do
local tween = running[i]
if not tween.isRunning then
drop(i)
continue
end
local t = (now - tween.startedAt) / tween.duration
if t >= 1 then
drop(i)
tween.isRunning = false
tween.current = tween.target
tween.apply(tween.current)
local done = tween.done
tween.done = nil
if done then
finish(tween, done)
end
continue
end
if t > 0 then
tween.current = tween.from + (tween.target - tween.from) * sample(tween.curve, t)
tween.apply(tween.current)
end
i += 1
end
end
local function stepLoops(now, dt)
local i = 1
while i <= #loops do
local loop = loops[i]
if loop.isAlive then
loop.run(now, dt)
i += 1
else
table.remove(loops, i)
end
end
end
local function step(dt)
local now = clock()
stepTweens(now)
stepLoops(now, dt)
if #running == 0 and #loops == 0 and connection then
connection:Disconnect()
connection = nil
end
end
local function wake()
if not connection then
connection = runService.PreRender:Connect(step)
end
end
function Motion.value(scope, initial, apply)
local tween = {
current = initial,
from = initial,
target = initial,
startedAt = 0,
duration = 0,
curve = "linear",
isRunning = false,
apply = apply,
done = nil,
stamp = 0,
}
Cleaner.add(scope, function()
tween.isRunning = false
tween.done = nil
tween.stamp += 1
end)
apply(initial)
return tween
end
function Motion.set(tween, value)
local at = if tween.isRunning then table.find(running, tween) else nil
if at then
drop(at)
end
tween.isRunning = false
tween.done = nil
tween.stamp += 1
tween.current, tween.target = value, value
tween.apply(value)
end
function Motion.to(tween, target, duration, curve, delay, done)
if tween.isRunning and tween.target == target and not done then
return
end
local length = if isCalm then min(duration, CALM_LIMIT) else duration
local wait = if isCalm then 0 else delay or 0
if length <= 0 or (tween.current == target and wait == 0 and not tween.isRunning) then
Motion.set(tween, target)
if done then
finish(tween, done)
end
return
end
tween.stamp += 1
tween.from, tween.target = tween.current, target
tween.startedAt = clock() + wait
tween.duration = length
tween.curve = curve
tween.done = done
if not tween.isRunning then
tween.isRunning = true
table.insert(running, tween)
end
wake()
end
function Motion.loop(scope, run)
local loop = { run = run, isAlive = true }
table.insert(loops, loop)
wake()
local function stop()
loop.isAlive = false
end
Cleaner.add(scope, stop)
return stop
end
function Motion.follow(scope, initial, rate, settled, apply)
local value, target = initial, initial
local running = nil
local function rest()
local own = running
if own then
running = nil
Cleaner.destroy(own)
end
end
local function set(wanted)
rest()
value, target = wanted, wanted
apply(wanted)
end
apply(initial)
return {
set = set,
to = function(wanted)
if isCalm then
set(wanted)
return
end
target = wanted
if running then
return
end
local own = Cleaner.new(scope)
running = own
Motion.loop(own, function(_now, dt)
value += (target - value) * (1 - exp(-rate * dt))
if abs(target - value) < settled then
value = target
rest()
end
apply(value)
end)
end,
target = function()
return target
end,
isMoving = function()
return running ~= nil
end,
}
end
function Motion.setCalm(calm)
isCalm = calm
end
function Motion.isCalm()
return isCalm
end
return table.freeze(Motion)
end
modules["backend/pointer"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local userInput = Env.service("UserInputService")
local guiService = Env.service("GuiService")
local RATE = 22
local SETTLED = 0.45







local Pointer = {}
function Pointer.isPress(input)
return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end
function Pointer.onRelease(scope, input, run)
local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
Cleaner.add(scope, userInput.InputEnded:Connect(function(ended)
if ended == input or (isMouse and ended.UserInputType == Enum.UserInputType.MouseButton1) then
run()
end
end))
end
function Pointer.position()
local inset = guiService:GetGuiInset()
return userInput:GetMouseLocation() - inset
end
function Pointer.drag(scope, handle, begin)
Cleaner.add(scope, handle.InputBegan:Connect(function(input)
if not Pointer.isPress(input) then
return
end
local isTouch = input.UserInputType == Enum.UserInputType.Touch
local start = if isTouch then Vector2.new(input.Position.X, input.Position.Y) else Pointer.position()
local move, release = begin(start)
local dragging = Cleaner.new(scope)
if isTouch then
Cleaner.add(dragging, userInput.InputChanged:Connect(function(changed)
if changed == input then
local now = Vector2.new(changed.Position.X, changed.Position.Y)
move(now - start, now)
end
end))
else
local last = start
Motion.loop(dragging, function(_now, _dt)
local now = Pointer.position()
if now ~= last then
last = now
move(now - start, now)
end
end)
end
Pointer.onRelease(dragging, input, function()
Cleaner.destroy(dragging)
if release then
release()
end
end)
end))
end
function Pointer.glide(scope, handle, glider)
Pointer.drag(scope, handle, function(_start)
if glider.grab then
glider.grab()
end
local origin = glider.shown()
local aim, at = origin, origin
local isHeld = true
local own = Cleaner.new(scope)
Motion.loop(own, function(_now, dt)
at = at:Lerp(aim, 1 - math.exp(-RATE * dt))
if (aim - at).Magnitude < SETTLED then
at = aim
end
glider.put(at)
if not isHeld and at == aim then
Cleaner.destroy(own)
end
end)
return function(offset)
aim = glider.bound(origin + offset)
end, function()
isHeld = false
if glider.drop then
glider.drop(aim)
end
end
end)
end
function Pointer.onPressOutside(scope, areas, run)
Cleaner.add(scope, userInput.InputBegan:Connect(function(input)
if not Pointer.isPress(input) then
return
end
local at = input.Position
for _, area in areas do
local corner, size = area.AbsolutePosition, area.AbsoluteSize
if at.X >= corner.X and at.Y >= corner.Y and at.X <= corner.X + size.X and at.Y <= corner.Y + size.Y then
return
end
end
run()
end))
end
return table.freeze(Pointer)
end
modules["backend/schema/edit"] = function(...)
local Edit = {}
local function find(page, title)
for _, section in page.sections do
if section.title == title then
return section
end
end
return nil
end
local function rowNamed(row, name)
if row.kind == "pair" then
return row.left.name == name or row.right.name == name
end
return row.name == name
end
local function merge(page, from, into, before)
local source, target = find(page, from), find(page, into)
if not source or not target or source == target then
return
end
local at = #target.rows + 1
for index, row in target.rows do
if before and rowNamed(row, before) then
at = index
break
end
end
for offset, row in source.rows do
table.insert(target.rows, at + offset - 1, row)
end
table.remove(page.sections, table.find(page.sections, source))
end
function Edit.apply(schema, edits)
for name, edit in edits do
local page = schema.byName[name]
if not page then
continue
end
for _, step in edit.merge or {} do
merge(page, step.from, step.into, step.before)
end
for old, new in edit.rename or {} do
local section = find(page, old)
if section then
section.title = new
end
end
end
end
return table.freeze(Edit)
end
modules["backend/schema"] = function(...)
local import = ...
local Signal = import("backend/signal")
local Edit = import("backend/schema/edit")
local Register = import("backend/schema/register")
local Schema = {}
local ICONS = {
Home = "home",
Shoot = "target",
Defend = "shield",
Handle = "hand",
Player = "user",
Visuals = "eye",
Locker = "shirt",
Help = "help",
Customization = "sliders",
General = "gear",
Config = "file",
Updates = "bell",
}
function Schema.new()
return { pages = {}, byName = {}, controls = {}, changed = Signal.new() }
end
function Schema.page(schema, name, options)
local known = schema.byName[name]
if known then
return known
end
local chosen = options or {}
local page = {
name = name,
label = chosen.label or name,
group = chosen.group or "Main",
icon = chosen.icon or ICONS[name] or "grid",
subtitle = chosen.subtitle or "",
tag = chosen.tag,
gate = chosen.gate,
hasMeteors = chosen.meteors == true,
isLate = chosen.late == true,
isHome = name == "Home",
sections = {},
}
schema.byName[name] = page
if page.isHome then
table.insert(schema.pages, 1, page)
else
table.insert(schema.pages, page)
end
return page
end
function Schema.section(page, title)
for _, section in page.sections do
if section.title == title then
return section
end
end
local section = { title = title, rows = {} }
table.insert(page.sections, section)
return section
end
function Schema.add(schema, flags, page, list, control)
Register.control(schema, flags, page, control)
table.insert(list, control)
Signal.fire(schema.changed, page)
end
function Schema.ordered(schema)
local found = {}
for _, isLate in { false, true } do
for _, page in schema.pages do
if not page.isHome and page.isLate == isLate then
table.insert(found, page)
end
end
end
return found
end
Schema.bindId = Register.bindId
Schema.press = Register.press
Schema.edit = Edit.apply
return table.freeze(Schema)
end
modules["backend/schema/register"] = function(...)
local import = ...
local Env = import("backend/env")
local Flags = import("backend/flags")
local Walk = import("backend/schema/walk")
local LOCKED_REASON = "Your executor cannot do this"
local Register = {}
local DEFAULTS = {
toggle = function(control)
return control.default == true
end,
slider = function(control)
return control.default or control.min
end,
dropdown = function(control)
local values = if type(control.values) == "function" then control.values() else control.values
return control.default or values[1] or "None"
end,
color = function(control)
return control.default
end,
input = function(control)
return control.default or ""
end,
}
DEFAULTS.segment = DEFAULTS.dropdown
function Register.bindId(control)
if control.kind == "toggle" then
return if control.bindable == false then nil else control.flag
elseif control.kind == "button" then
return if control.bind then `bind:{control.bind}` else nil
end
return nil
end
function Register.press(flags, item)
return function()
if item.flag then
Flags.set(flags, item.flag, Flags.get(flags, item.flag) ~= true)
end
if item.onClick then
item.onClick()
end
end
end
local function keptOff(_value)
return false
end
local function limitOf(control)
if control.kind == "toggle" then
return if control.locked then keptOff else nil
elseif control.kind ~= "slider" or control.unclamped then
return nil
end
return function(value)
return if type(value) == "number" then math.clamp(value, control.min, control.max) else value
end
end
local function one(schema, flags, page, control)
if not Env.canRun(control.needs) then
control.locked = LOCKED_REASON
end
local gate = page.gate
if gate and control.flag ~= gate and not control.exempt then
control.gate = gate
end
local default = DEFAULTS[control.kind]
if default then
control.flag = control.flag or `{page.name}/{control.name}`
local isLocked = control.locked ~= nil
local start = if isLocked and control.kind == "toggle" then false else default(control)
Flags.define(flags, control.flag, start, control.save ~= false and not isLocked, if isLocked then nil else control.onChange, limitOf(control))
schema.controls[control.flag] = control
end
local bind = Register.bindId(control)
if bind then
schema.controls[bind] = control
end
if control.kind == "grid" then
for _, item in control.items do
if item.bind then
schema.controls[`bind:{item.bind}`] = { kind = "button", name = item.name, locked = control.locked, gate = control.gate, owner = control.owner, onClick = Register.press(flags, item) }
end
end
end
end
local function own(control)
if control.kind ~= "cards" then
return
end
for _, card in control.items do
local master = card.master
if not master then
continue
end
for _, list in { card.controls, card.advanced } do
for _, child in list do
Walk.each(child, function(inner)
inner.owner = master
end)
end
end
end
end
function Register.control(schema, flags, page, control)
Walk.each(control, own)
Walk.each(control, function(child)
one(schema, flags, page, child)
end)
end
return table.freeze(Register)
end
modules["backend/schema/walk"] = function(...)
local Walk = {}
local function append(into, list)
for _, control in list do
table.insert(into, control)
end
end
local function children(control)
local found = {}
if control.kind == "pair" then
append(found, { control.left, control.right })
elseif control.kind == "advanced" then
append(found, control.controls)
elseif control.kind == "cards" then
for _, card in control.items do
if card.master then
table.insert(found, card.master)
end
append(found, card.controls)
append(found, card.advanced)
end
elseif control.kind == "chips" then
for _, chip in control.items do
table.insert(found, chip.toggle)
end
elseif control.kind == "list" then
for _, row in control.items do
append(found, row.controls)
end
elseif control.kind == "palette" then
append(found, control.items)
elseif control.kind == "color" and control.toggle then
table.insert(found, control.toggle)
elseif control.kind == "matrix" then
for _, row in control.rows do
for _, cell in row.cells do
if cell then
table.insert(found, cell.toggle)
end
end
end
end
return found
end
function Walk.each(control, visit)
visit(control)
for _, child in children(control) do
Walk.each(child, visit)
end
end
return table.freeze(Walk)
end
modules["backend/search"] = function(...)
local import = ...
local Kinds = import("shared/kinds")
local Walk = import("backend/schema/walk")
local LIMIT = 40
local Search = {}
local function words(page, section, control)
local parts = { page.label, section.title, control.keywords or "" }
for _, value in { control.name, control.text } do
if type(value) == "string" then
table.insert(parts, value)
end
end
if control.info then
table.insert(parts, table.concat(control.info.lines, " "))
end
return string.lower(table.concat(parts, " "))
end
local function nameRank(control, wanted)
local name = if type(control.name) == "string" then string.lower(control.name) else ""
if string.sub(name, 1, #wanted) == wanted then
return 1
end
return if string.find(name, wanted, 1, true) then 2 else 3
end
local function matches(haystack, query)
for word in string.gmatch(query, "%S+") do
if not string.find(haystack, word, 1, true) then
return false
end
end
return true
end

local function hitOf(page, section, control, isSub)
return { page = page, section = section, control = control, isSub = isSub }
end
local function feature(page, section, card, master, wanted)
local about = string.lower(`{card.title} {card.text or ""} {card.keywords or ""}`)
local rank = nameRank(master, wanted)
local isNamed = rank < 3
local subs = {}
local isSubFound = false
for _, list in { card.controls, card.advanced } do
for _, row in list do
Walk.each(row, function(control)
if not Kinds.controls[control.kind] then
return
end
local isMatch = matches(words(page, section, control), wanted)
isSubFound = isSubFound or isMatch
if isNamed or isMatch then
table.insert(subs, hitOf(page, section, control, true))
end
end)
end
end
if not isSubFound and not matches(`{words(page, section, master)} {about}`, wanted) then
return nil
end
table.insert(subs, 1, hitOf(page, section, master, false))
return { hits = subs, rank = rank }
end
local function units(page, section, wanted)
local found = {}
local function single(control)
if Kinds.controls[control.kind] and matches(words(page, section, control), wanted) then
table.insert(found, { hits = { hitOf(page, section, control, false) }, rank = nameRank(control, wanted) })
end
end
for _, row in section.rows do
if row.kind ~= "cards" then
Walk.each(row, single)
continue
end
for _, card in row.items do
local master = card.master
if master then
local unit = feature(page, section, card, master, wanted)
if unit then
table.insert(found, unit)
end
else
for _, list in { card.controls, card.advanced } do
for _, inner in list do
Walk.each(inner, single)
end
end
end
end
end
return found
end
function Search.run(schema, query, onlyPage)
local hits = {}
local wanted = string.lower(string.match(query, "^%s*(.-)%s*$") or "")
if wanted == "" then
return hits
end
local sections = { {}, {}, {} }
for _, page in schema.pages do
if onlyPage and page.label ~= onlyPage then
continue
end
for _, section in page.sections do
local ranked = { {}, {}, {} }
for _, unit in units(page, section, wanted) do
table.insert(ranked[unit.rank], unit)
end
local own = {}
local best = nil
for rank, group in ranked do
if #group > 0 then
best = best or rank
table.move(group, 1, #group, #own + 1, own)
end
end
if best then
table.insert(sections[best], own)
end
end
end
for _, group in sections do
for _, own in group do
for _, unit in own do
table.move(unit.hits, 1, math.min(#unit.hits, LIMIT - #hits), #hits + 1, hits)
end
end
end
return hits
end
return table.freeze(Search)
end
modules["backend/seen"] = function(...)
local import = ...
local Json = import("backend/json")
local Storage = import("backend/storage")
local KEYS = { "discord_opened", "welcome_seen", "thanks_seen", "keybind_seen", "update_seen" }
local UPDATE, VERSION = "update_seen", "update_version"

local Seen = {}
function Seen.open(folder, version)
local path = `{folder}/ui_seen.json`
local saved = Json.read(path) or {}
local values = { [VERSION] = saved[VERSION] }
local hasOld = false
for _, key in KEYS do
local old = `{folder}/{key}.txt`
local text = Storage.read(old)
if text then
hasOld = true
if key == UPDATE then
values[VERSION] = values[VERSION] or string.match(text, "^%s*(.-)%s*$")
end
end
values[key] = saved[key] == true or text ~= nil
end
local function write()
return Json.write(path, values)
end
if hasOld and write() then
for _, key in KEYS do
Storage.delete(`{folder}/{key}.txt`)
end
end
return {
has = function(key)
return values[key] == true and (key ~= UPDATE or values[VERSION] == version)
end,
mark = function(key)
values[key] = true
if key == UPDATE then
values[VERSION] = version
end
return write()
end,
}
end
return table.freeze(Seen)
end
modules["backend/settings/defaults"] = function(...)
local Defaults = {}
Defaults.SCALE = 0.95
Defaults.LIMITS = table.freeze({
scale = table.freeze({ min = 0.5, max = 1.5 }),
opacity = table.freeze({ min = 0, max = 1 }),
})
function Defaults.limit(key, value)
local range = (Defaults.LIMITS )[key]
return if range and type(value) == "number" then math.clamp(value, range.min, range.max) else value
end
function Defaults.look(scale)
return { theme = "Christmas", scale = scale, isSeeThrough = false, opacity = 1, lessMotion = false, blur = false, lowEnd = false, isAnimated = true }
end
function Defaults.create(keybind, scale)
local values = Defaults.look(scale)
values.keybind = keybind
values.antiAfk = false
values.hideName = false
values.hideStyle = "Blur"
values.hideEveryone = false
values.hideRemove = false
values.hideText = ""
values.notifications = true
values.notifyCorner = "TopLeft"
values.watermark = true
values.watermarkCorner = "TopLeft"
values.watermarkX = -1
values.watermarkY = -1
values.startHidden = false
values.hideLoader = false
values.compactSidebar = true
values.sidebarWidth = 0
values.autoReload = true
values.configName = ""
values.selectedConfig = "None"
values.defaultScope = "All Games"
return values
end
return table.freeze(Defaults)
end
modules["backend/settings"] = function(...)
local import = ...
local Json = import("backend/json")
local Signal = import("backend/signal")
local Defaults = import("backend/settings/defaults")
local SAVE_DELAY = 0.4
local SHARED = "oklo scripts/ui_shared.json"
local SEASON = "christmas-2026"
local Settings = {}
Settings.LIMITS = Defaults.LIMITS
Settings.SCALE = Defaults.SCALE
local function load(settings)
local saved = Json.read(settings.path)
if not saved then
return true
end
local values = saved.values 
for key, current in settings.values do
local value = if values then values[key] else nil
if typeof(value) == typeof(current) then
settings.values[key] = Defaults.limit(key, value)
end
end
for target, source in { binds = saved.binds, openCards = saved.openCards } do
local into = (settings )[target]
for key, value in (if type(source) == "table" then source else {})  do
into[key] = value
end
end
if saved.season ~= SEASON then
settings.values.theme = "Christmas"
return true
end
return false
end
local function syncShared(settings)
local existing = Json.read(SHARED)
local data = if type(existing) == "table" then table.clone(existing) else {}
local startHidden = settings.values.startHidden == true
local hideLoader = settings.values.hideLoader == true
if data.StartHidden ~= startHidden or data.HideLoader ~= hideLoader then
data.StartHidden = startHidden
data.HideLoader = hideLoader
Json.write(SHARED, data)
end
end
function Settings.new(folder, keybind, scale)
local settings = {
values = Defaults.create(keybind, scale),
binds = {},
openCards = {},
path = `{folder}/ui.json`,
changed = Signal.new(),
bindsChanged = Signal.new(),
isSaveQueued = false,
}
if load(settings) then
Settings.save(settings)
end
syncShared(settings)
return settings
end
function Settings.save(settings)
if settings.isSaveQueued then
return
end
settings.isSaveQueued = true
task.delay(SAVE_DELAY, function()
settings.isSaveQueued = false
Json.write(settings.path, { season = SEASON, values = settings.values, binds = settings.binds, openCards = settings.openCards })
end)
end
function Settings.get(settings, key)
return settings.values[key]
end
function Settings.set(settings, key, value)
local kept = Defaults.limit(key, value)
if settings.values[key] == kept then
return
end
settings.values[key] = kept
if key == "startHidden" or key == "hideLoader" then
syncShared(settings)
end
Signal.fire(settings.changed, key)
Settings.save(settings)
end
function Settings.setBind(settings, id, key)
settings.binds[id] = key 
Signal.fire(settings.bindsChanged, id)
Settings.save(settings)
end
function Settings.setOpen(settings, id, isOpen)
settings.openCards[id] = if isOpen then true else nil 
Settings.save(settings)
end
function Settings.resetLook(settings)
for key, value in Defaults.look(Settings.SCALE) do
Settings.set(settings, key, value)
end
end
return table.freeze(Settings)
end
modules["backend/signal"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Signal = {}
function Signal.new()
return { listeners = {} }
end
function Signal.connect(scope, signal, listener)
table.insert(signal.listeners, listener)
Cleaner.add(scope, function()
local at = table.find(signal.listeners, listener)
if at then
table.remove(signal.listeners, at)
end
end)
end
function Signal.fire(signal, value)
for _, listener in table.clone(signal.listeners) do
task.spawn(listener, value)
end
end
return table.freeze(Signal)
end
modules["backend/storage"] = function(...)
local import = ...
local Env = import("backend/env")
local readFile, writeFile, isFile, isFolder = Env.readFile, Env.writeFile, Env.isFile, Env.isFolder
local makeFolder, deleteFile, listFiles = Env.makeFolder, Env.deleteFile, Env.listFiles
local Storage = {}
function Storage.exists(path)
if not isFile then
return false
end
local ok, found = pcall(isFile, path)
return ok and found == true
end
local function ensureFolder(path)
if not isFolder or not makeFolder then
return
end
local built = ""
for part in string.gmatch(path, "[^/\\]+") do
built = if built == "" then part else `{built}/{part}`
local ok, found = pcall(isFolder, built)
if ok and not found then
pcall(makeFolder, built)
end
end
end
function Storage.read(path)
if not readFile or not Storage.exists(path) then
return nil
end
local ok, content = pcall(readFile, path)
return if ok then content else nil
end
function Storage.write(path, content)
if not writeFile then
return false
end
local folder = string.match(path, "^(.*)[/\\][^/\\]+$")
if folder then
ensureFolder(folder)
end
return (pcall(writeFile, path, content))
end
function Storage.delete(path)
if deleteFile and Storage.exists(path) then
pcall(deleteFile, path)
end
end
function Storage.names(folder, extension)
local names = {}
if not listFiles then
return names
end
ensureFolder(folder)
local ok, paths = pcall(listFiles, folder)
for _, path in if ok then paths else {} do
local name = string.match(path, "([^/\\]+)$")
if name and string.sub(name, -#extension) == extension then
table.insert(names, string.sub(name, 1, -#extension - 1))
end
end
table.sort(names)
return names
end
return table.freeze(Storage)
end
modules["backend/teleport"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local players = Env.service("Players")
local REARM = 15
local Teleport = {}
function Teleport.hook(scope, source, isEnabled)
local queue = Env.queueTeleport
if not queue then
return false
end
local player = players.LocalPlayer
if not player then
return false
end
local queuedAt = -math.huge
Cleaner.add(scope, player.OnTeleport:Connect(function(state)
if state == Enum.TeleportState.Failed then
queuedAt = -math.huge
return
end
local now = os.clock()
if now - queuedAt < REARM or not isEnabled() then
return
end
local ok, code = pcall(source)
if ok and type(code) == "string" and code ~= "" then
queuedAt = now
if not pcall(queue, code) then
queuedAt = -math.huge
end
end
end))
return true
end
return table.freeze(Teleport)
end
modules["backend/theme"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Presets = import("backend/theme/presets")
local FADE = 0.35

local painters = {}
local current = table.clone(Presets.default)
local source = current
local target = Presets.default
local fader = nil
local owner = Cleaner.new()
local Theme = {}
local function repaint()
for _, painter in painters do
painter(current)
end
end
local function blend(share)
local mixed = table.clone(target)
for key, value in target  do
if typeof(value) == "Color3" then
(mixed )[key] = ((source )[key] ):Lerp(value, share)
end
end
current = mixed
repaint()
end
function Theme.names()
local names = table.create(#Presets.list)
for _, palette in Presets.list do
table.insert(names, palette.name)
end
return names
end
function Theme.find(name)
for _, palette in Presets.list do
if palette.name == name then
return palette
end
end
return Presets.default
end
function Theme.current()
return current
end
function Theme.apply(name, isInstant)
local chosen = Theme.find(name)
if chosen == target then
return
end
source, target = current, chosen
local tween = fader
if not tween then
tween = Motion.value(owner, 1, function() end)
tween.apply = blend
fader = tween
end
local running = tween 
if isInstant then
Motion.set(running, 1)
return
end
running.current, running.target = 0, 0
Motion.to(running, 1, FADE, "css")
end
function Theme.paint(scope, painter)
table.insert(painters, painter)
Cleaner.add(scope, function()
local at = table.find(painters, painter)
if at then
table.remove(painters, at)
end
end)
painter(current)
end
return table.freeze(Theme)
end
modules["backend/theme/presets"] = function(...)
local import = ...
local Color = import("shared/color")
local rgb = Color.rgb
local brand = {
name = "Default",
bg = rgb(20, 20, 20),
solid = rgb(25, 22, 23),
glass = rgb(28, 21, 23),
sheet = rgb(31, 26, 27),
menu = rgb(30, 25, 26),
ink = rgb(255, 248, 240),
wing = rgb(142, 28, 68),
wingHover = rgb(151, 41, 78),
pink = rgb(255, 112, 154),
dim = rgb(189, 180, 179),
faint = rgb(141, 132, 134),
list = rgb(226, 216, 216),
onInk = rgb(26, 20, 22),
off = rgb(49, 47, 47),
offHover = rgb(73, 70, 70),
discord = rgb(88, 101, 242),
shade = rgb(0, 0, 0),
rimTail = rgb(255, 112, 154),
rimHead = rgb(255, 248, 240),
sky = {},
particles = nil,
isGlass = false,
veil = 1,
}
local function derive(name, main, accent, rimHead, sky, particles)
local ink = rgb(255, 255, 255):Lerp(accent, 0.08)
local palette = table.clone(brand)
palette.name = name
palette.bg = main
palette.solid = main:Lerp(accent, 0.05)
palette.glass = main:Lerp(accent, 0.07)
palette.sheet = main:Lerp(ink, 0.05)
palette.menu = main:Lerp(ink, 0.045)
palette.ink = ink
palette.wing = accent:Lerp(main, 0.45)
palette.wingHover = accent:Lerp(main, 0.38)
palette.pink = accent
palette.dim = ink:Lerp(main, 0.26)
palette.faint = ink:Lerp(main, 0.44)
palette.list = ink:Lerp(main, 0.1)
palette.onInk = main
palette.off = main:Lerp(ink, 0.13)
palette.offHover = main:Lerp(ink, 0.23)
palette.rimTail = accent
palette.rimHead = rimHead
palette.sky = sky
palette.particles = particles
return palette
end
local function paper()
local palette = table.clone(brand)
palette.name = "Light"
palette.bg = rgb(244, 240, 236)
palette.solid = rgb(255, 252, 249)
palette.glass = rgb(255, 251, 248)
palette.sheet = rgb(255, 252, 250)
palette.menu = rgb(252, 248, 245)
palette.ink = rgb(32, 24, 27)
palette.dim = rgb(95, 84, 86)
palette.faint = rgb(129, 118, 120)
palette.list = rgb(58, 47, 50)
palette.onInk = rgb(255, 248, 240)
palette.off = rgb(221, 214, 211)
palette.offHover = rgb(206, 198, 195)
palette.pink = rgb(190, 43, 94)
palette.rimTail = rgb(190, 43, 94)
palette.rimHead = rgb(142, 28, 68)
return palette
end
local dark = derive("Dark", rgb(17, 17, 18), rgb(244, 244, 247), rgb(150, 150, 160), { rgb(17, 17, 18), rgb(34, 34, 37), rgb(22, 22, 24), rgb(44, 44, 48) }, nil)
dark.wing = rgb(92, 92, 100)
dark.wingHover = rgb(106, 106, 114)
local function glossy()
local palette = table.clone(dark)
palette.name = "Glossy"
palette.isGlass = true
palette.veil = 0.45
return palette
end
local christmas = {
name = "Christmas",
bg = rgb(8, 21, 13),
solid = rgb(14, 34, 23),
glass = rgb(10, 29, 18),
sheet = rgb(18, 38, 26),
menu = rgb(16, 35, 24),
ink = rgb(255, 248, 239),
wing = rgb(179, 18, 42),
wingHover = rgb(204, 26, 53),
pink = rgb(242, 193, 78),
dim = rgb(191, 203, 194),
faint = rgb(132, 149, 139),
list = rgb(225, 233, 227),
onInk = rgb(8, 21, 13),
off = rgb(26, 48, 35),
offHover = rgb(40, 68, 51),
discord = rgb(88, 101, 242),
shade = rgb(4, 16, 9),
rimTail = rgb(179, 18, 42),
rimHead = rgb(255, 241, 201),
sky = { rgb(5, 61, 31), rgb(199, 26, 56), rgb(255, 219, 143), rgb(8, 21, 13) },
particles = "flakes",
isGlass = false,
veil = 1,
}
local list = {
christmas,
brand,
glossy(),
dark,
paper(),
derive("Midnight Steel", rgb(15, 17, 24), rgb(125, 175, 255), rgb(205, 228, 255), { rgb(14, 17, 27), rgb(26, 33, 52), rgb(40, 50, 78), rgb(18, 23, 37) }, "orbs"),
derive("Deep Ocean", rgb(8, 18, 34), rgb(70, 190, 255), rgb(160, 235, 255), { rgb(10, 60, 120), rgb(20, 100, 170), rgb(30, 140, 190), rgb(15, 80, 140) }, nil),
derive("Midnight Galaxy", rgb(12, 10, 34), rgb(150, 130, 255), rgb(110, 200, 255), { rgb(40, 30, 120), rgb(80, 50, 170), rgb(30, 60, 150), rgb(110, 60, 180) }, "stars"),
derive("Arctic Ice", rgb(16, 26, 36), rgb(150, 225, 255), rgb(235, 250, 255), { rgb(50, 110, 150), rgb(80, 150, 190), rgb(110, 180, 210), rgb(60, 120, 170) }, "snow"),
derive("Lavender Haze", rgb(28, 22, 42), rgb(200, 170, 255), rgb(240, 225, 255), { rgb(130, 100, 190), rgb(170, 130, 220), rgb(110, 90, 170), rgb(190, 150, 230) }, "motes"),
derive("Black Hole", rgb(4, 3, 8), rgb(255, 150, 60), rgb(150, 80, 255), { rgb(6, 4, 14), rgb(70, 28, 8), rgb(10, 6, 24), rgb(120, 54, 12) }, "stars"),
derive("Ink Wash", rgb(14, 14, 18), rgb(220, 210, 190), rgb(150, 160, 200), { rgb(40, 42, 56), rgb(70, 72, 90), rgb(30, 30, 40), rgb(100, 100, 116) }, "dust"),
}
local Presets = {}
Presets.list = list
Presets.default = christmas
return table.freeze(Presets)
end
modules["frontend/action"] = function(...)
local import = ...
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Press = import("frontend/press")
local Text = import("frontend/text")
local Icons = import("frontend/icons")
local SIDE = 12

















local Action = {}
function Action.new(scope, parent, options)
local height = options.height or Tokens.size.control
local isPrimary = options.isPrimary == true
local isDisabled = options.isDisabled == true
local isFitted = options.width == nil and not options.isFull
local lead = if options.icon then Tokens.size.icon + Tokens.space.snug else 0
local function fit(text)
return UDim2.fromOffset(if isFitted then math.max(options.least or 0, Text.width(text, Tokens.text.button) + lead + SIDE * 2) else options.width or 0, height)
end
local root = Gui.button(parent, {
Size = if options.isFull then UDim2.new(1, 0, 0, height) else fit(options.label),
LayoutOrder = options.order or 0,
Active = not isDisabled,
})
local back = Press.back(root, Tokens.radius.small)
local face = Gui.frame(root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) })
Gui.padding(face, 0, SIDE)
local layout = Gui.row(face, Tokens.space.snug, Enum.HorizontalAlignment.Center)
layout.Padding = UDim.new(0, Tokens.space.snug)
local label = Text.new(scope, face, options.label, Tokens.text.button, "ink", { LayoutOrder = 1 })
label.Visible = options.label ~= ""
local icon = if options.icon then Icons.new(scope, face, options.icon, "ink", Tokens.size.icon, { LayoutOrder = 0 }) else nil
local hover = nil
local press = nil
local function draw(_share, palette)
local share = if hover and not isDisabled then hover.current else 0
local sunk = if press and not isDisabled then press.current else 0
local light = if palette.ink.R > 0.5 then palette.ink else palette.onInk
local content = if isDisabled then palette.faint elseif isPrimary then light else palette.ink
back.BackgroundColor3 = if isPrimary and not isDisabled then palette.wing:Lerp(palette.wingHover, share) else palette.ink
local ghost = Tokens.alpha.ghost + (Tokens.alpha.ghostHover - Tokens.alpha.ghost) * share
back.BackgroundTransparency = if isPrimary and not isDisabled then 0 else 1 - ghost
label.TextColor3 = content
label.TextTransparency = Press.fade(0, sunk)
if icon then
icon.ImageColor3 = content
icon.ImageTransparency = label.TextTransparency
end
end
hover = Hover.driven(scope, root, draw, Tokens.time.hover)
press = Press.driven(scope, root, back, draw)
return {
root = root,
setLabel = function(value)
if label.Text ~= value then
label.Text = value
label.Visible = value ~= ""
if isFitted then
root.Size = fit(value)
end
end
end,
setPrimary = function(wanted)
if wanted ~= isPrimary then
isPrimary = wanted
draw(0, Theme.current())
end
end,
setDisabled = function(wanted)
if wanted ~= isDisabled then
isDisabled = wanted
root.Active = not wanted
draw(0, Theme.current())
end
end,
}
end
return table.freeze(Action)
end
modules["frontend/advanced"] = function(...)
local import = ...
local Fold = import("frontend/fold")
local View = import("frontend/view")
local Advanced = {}
function Advanced.render(mount, control)
local id, title = Fold.advancedId(control)
return Fold.new(mount, mount.parent, {
id = id,
title = title,
count = #control.controls,
isOpen = control.isOpen,
order = mount.order,
build = function(body)
for i, child in control.controls do
mount.render(View.within(mount, body, nil, i), child)
end
end,
})
end
return table.freeze(Advanced)
end
modules["frontend/announce"] = function(...)
local ON, OFF = "Enabled", "Disabled"
local Announce = {}
Announce.on = ON
Announce.off = OFF
local function say(services, host, control, note)
local name = control.name
if services.settings.values.notifications and services.options.announce and type(name) == "string" then
host.notify(name, note)
end
end
function Announce.toggled(services, host, control, isOn)
say(services, host, control, if isOn then ON else OFF)
end
function Announce.picked(services, host, control, value)
say(services, host, control, `Set to {value}`)
end
return table.freeze(Announce)
end
modules["frontend/app"] = function(...)
local import = ...
local Account = import("backend/account")
local Assets = import("backend/assets")
local AtlasData = import("frontend/icons/atlasData")
local RibbonData = import("frontend/background/ribbonData")
local SoftData = import("frontend/soft/softData")
local AntiAfk = import("backend/antiafk")
local Cleaner = import("backend/cleaner")
local Config = import("backend/config")
local Discord = import("backend/discord")
local Env = import("backend/env")
local HideName = import("backend/hidename")
local Keys = import("backend/keys")
local Motion = import("backend/motion")
local Signal = import("backend/signal")
local Teleport = import("backend/teleport")
local Theme = import("backend/theme")
local Blur = import("frontend/blur")
local Controls = import("frontend/controls")
local Dialog = import("frontend/dialog")
local Glass = import("frontend/glass")
local Flyouts = import("frontend/flyout")
local Modals = import("frontend/modal")
local Notices = import("frontend/notices")
local Notify = import("frontend/notify")
local Opener = import("frontend/opener")
local Panel = import("frontend/panel")
local Popups = import("frontend/popups")
local Screen = import("frontend/screen")
local Watermark = import("frontend/watermark")
local Window = import("frontend/window")
local Shell = import("frontend/app/shell")
local Shortcuts = import("frontend/app/shortcuts")
local RELOAD = "__OkloReload"
local UNLOAD_DELAY = 0.45










local App = {}
local HIDING = { HideName = "hideName", HideStyle = "hideStyle", HideEveryone = "hideEveryone", HideRemove = "hideRemove", HideText = "hideText" }
local function hiding(scope, settings)
local hider = HideName.new(function(flag)
return settings.values[HIDING[flag]]
end)
local heartbeat = nil
local function disconnect()
if heartbeat then
heartbeat:Disconnect()
heartbeat = nil
end
end
local function sync()
if settings.values.hideName == true then
if not heartbeat then
local runService = Env.service("RunService")
heartbeat = runService.Heartbeat:Connect(function()
hider:step(os.clock())
end)
end
else
disconnect()
hider:step(os.clock())
end
end
local listener = function()
sync()
end
table.insert(settings.changed.listeners, listener)
Cleaner.add(scope, function()
disconnect()
local at = table.find(settings.changed.listeners, listener)
if at then
table.remove(settings.changed.listeners, at)
end
hider:shutdown()
end)
sync()
end
local function hiddenNotice(services)
return `Menu started hidden, press {Keys.short(services.settings.values.keybind)} to open it`
end
function App.new(services)
local scope, options, settings = services.scope, services.options, services.settings
Theme.apply(settings.values.theme, true)
Motion.setCalm(settings.values.lessMotion or settings.values.lowEnd)
Assets.prefetch({ AtlasData.file, SoftData.shadow, SoftData.dot, SoftData.glow, RibbonData.color })
local http = (Env.service("HttpService")) 
local screen = Screen.new(scope, http:GenerateGUID(false))
local window = Window.new(scope, services, screen)
Blur.new(scope, settings, window.shown)
Glass.start(scope, settings)
hiding(scope, settings)
AntiAfk.start(scope, settings)
local flyouts = Flyouts.new(scope, window.flyout)
local modals = Modals.new(scope, window.modal)
local notify = Notify.new(scope, screen, services)
local shell
local context
local guiService = Env.service("GuiService")
local isUnloading = false
local function setVisible(isVisible)
if isUnloading then
return
end
if not isVisible then
flyouts.close()
local selected = guiService.SelectedObject
if selected and selected:IsDescendantOf(window.root) then
guiService.SelectedObject = nil
end
end
window.setVisible(isVisible)
end
local function openPopup(name, arg)
local popup = Popups.make(context, name, arg)
if popup then
flyouts.close()
setVisible(true)
modals.open(popup)
end
end
local host = {
openPopup = openPopup,
closePopup = function()
flyouts.close()
modals.close(true)
end,
openFlyout = flyouts.open,
recenter = window.recenter,
notify = notify.say,
goTo = function(page, control)
modals.close(true, true)
shell.goTo(page, control)
end,
search = function(query, page)
shell.search(query, page)
end,
join = function()
if options.discord ~= "" then
Discord.join(options.discord)
openPopup("info", { title = "Discord", lines = { "Opened Discord and copied", "invite link to clipboard!" } })
end
end,
}
context = { services = services, host = host, render = Controls.render }
local mark = nil
local function unload()
if isUnloading then
return
end
setVisible(false)
isUnloading = true
local opener = (screen:FindFirstChild("Opener")) 
if opener then
opener.Visible = false
end
if mark then
mark.hide()
end
task.delay(UNLOAD_DELAY, function()
local hook = options.onUnload
if hook then
task.spawn(hook)
end
Cleaner.destroy(scope)
end)
end
local function ask(question, run)
openPopup("dialog", Dialog.question({ question }, run))
end
local reload = options.onReload
shell = Shell.new(scope, {
services = services,
host = host,
render = Controls.render,
window = window,
minimize = function()
setVisible(false)
end,
close = function()
ask("Are you sure you want to unload?", unload)
end,
reload = if reload
then function()
ask("Are you sure you want to reload?", function()
unload()
task.delay(UNLOAD_DELAY * 2, reload)
end)
end
else nil,
})
Signal.connect(scope, settings.changed, function(key)
if key == "theme" then
Theme.apply(settings.values.theme, not window.isVisible())
elseif key == "lessMotion" or key == "lowEnd" then
Motion.setCalm(settings.values.lessMotion or settings.values.lowEnd)
end
end)
local isStarted = false
return {
host = host,
isVisible = window.isVisible,
setVisible = setVisible,
setWidth = window.setWidth,
unload = unload,
panel = function(panel)
return Panel.new(scope, context, screen, panel, window.shown)
end,
autoLoad = function(source)
return Teleport.hook(scope, source, function()
return settings.values.autoReload
end)
end,
start = function()
if isStarted then
return
end
isStarted = true
local reload = (Env.globals )[RELOAD]
if type(reload) == "string" then
Teleport.hook(scope, function()
return reload
end, function()
return settings.values.autoReload
end)
end
local default = Config.defaultName(services.config)
if default then
Config.load(services.config, default, services.flags, settings)
end
Shortcuts.start(scope, services, host, {
root = window.root,
isOpen = window.isVisible,
toggle = function()
setVisible(not window.isVisible())
end,
escape = function()
if not flyouts.close() then
modals.close()
end
end,
cycle = shell.cycle,
})
shell.start()
mark = Watermark.new(scope, screen, services, host)
Opener.new(scope, screen, window.shown, function()
setVisible(true)
end)
if settings.values.startHidden then
notify.say(hiddenNotice(services))
else
setVisible(true)
Notices.run(services, host)
end
Account.load(services.account)
Account.report(options.title)
end,
}
end
return table.freeze(App)
end
modules["frontend/app/locate"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Walk = import("backend/schema/walk")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Fold = import("frontend/fold")
local Outline = import("frontend/outline")
local FLASH = 2
local MARGIN = 24

local Locate = {}
local function holds(row, target)
local isFound = false
Walk.each(row, function(control)
isFound = isFound or control == target
end)
return isFound
end
local function foldsAround(row, target)
local ids = {}
Walk.each(row, function(control)
if control.kind == "advanced" and control ~= target and holds(control, target) then
table.insert(ids, (Fold.advancedId(control)))
elseif control.kind == "cards" then
for _, card in control.items do
for _, child in card.advanced do
if holds(child, target) then
table.insert(ids, Fold.cardId(card.title))
end
end
end
end
end)
return ids
end
function Locate.find(page, target)
for index, section in page.sections do
for _, row in section.rows do
if holds(row, target) then
return { section = index, row = row, folds = foldsAround(row, target) }
end
end
end
return nil
end
local function frameOf(view, spot, target)
local found = view.roots[target] or view.roots[spot.row]
if found and found:FindFirstChildWhichIsA("UIGridStyleLayout") then
return found.Parent 
end
return found
end
function Locate.flash(sheet, spot, target)
local root = frameOf(sheet.view, spot, target)
if not root or sheet.scope.closed then
return
end
local scroll = sheet.scroll
local offset = root.AbsolutePosition.Y - scroll.frame.AbsolutePosition.Y
scroll.scrollTo(scroll.frame.CanvasPosition.Y + offset - MARGIN * Gui.scaleOf(root))
local own = Cleaner.new(sheet.scope)
Outline.light(own, root, { radius = Tokens.radius.normal })
task.delay(FLASH, Cleaner.destroy, own)
end
return table.freeze(Locate)
end
modules["frontend/app/shell"] = function(...)
local import = ...
local Schema = import("backend/schema")
local Settings = import("backend/settings")
local Cleaner = import("backend/cleaner")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Footer = import("frontend/footer")
local Header = import("frontend/header")
local Home = import("frontend/home")
local Kit = import("frontend/kit")
local Nav = import("frontend/nav")
local Sheet = import("frontend/sheet")
local Stage = import("frontend/stage")
local Text = import("frontend/text")
local View = import("frontend/view")
local Locate = import("frontend/app/locate")
local HOME_TOP = 44
local BLOCK_LEAST = 56
local HOME, SEARCH = "home", "search"














local Shell = {}
local function idOf(page)
return if page.isHome then HOME else `page:{page.name}`
end
local function ids(schema)
local found = if schema.byName.Home then { HOME } else {}
for _, page in Schema.ordered(schema) do
table.insert(found, idOf(page))
end
return found
end
local function titles(page)
local found = {}
if #page.sections > 1 then
for _, section in page.sections do
table.insert(found, if section.title == "" then page.label else Text.calm(section.title))
end
end
return found
end
function Shell.new(scope, context)
local services, window = context.services, context.window
local schema = services.schema
local current = ""
local chosen = {}
local finder = nil
local isFocusWanted = false
local open
local function sidebarBlock(own, parent, width, height)
local block = services.content.sidebar
if not block or height < (block.minHeight or BLOCK_LEAST) then
return
end
local view = View.new(own)
View.live(view, services, window.isVisible)
Kit.build({
services = services,
host = context.host,
view = view,
parent = parent,
surface = "page",
order = 0,
width = width,
render = context.render,
}, parent, width, height, block.build)
end
local nav = if services.options.noSidebar
then nil
else Nav.new(scope, window.body, services, {
pick = function(id)
if id == "settings" then
context.host.openPopup("settings", nil)
else
open(id)
end
end,
block = sidebarBlock,
})
local function left()
return if nav then Tokens.space.snug + nav.width() else 0
end
local header = Header.new(scope, window.body, services, {
minimize = context.minimize,
close = context.close,
section = function(index)
local page = schema.byName[string.sub(current, 6)]
if page then
chosen[page.name] = index
open(current)
end
end,
page = function(name)
open(`page:{name}`)
end,
})
local area = Gui.frame(window.body, { Name = "Area" })
local footer = Footer.new(scope, window.body)
local top = HOME_TOP
local function layout()
local x = left()
header.setLeft(x)
footer.place(x + Tokens.space.pad)
area.Position = UDim2.fromOffset(x + Tokens.space.gap, 0)
area.Size = UDim2.new(1, -x - Tokens.space.gap, 1, 0)
end
local stage = Stage.new(scope, area, {
services = services,
host = context.host,
render = context.render,
width = function()
return window.size().X - left() - Tokens.space.gap
end,
isShown = window.isVisible,
})
local function show(isInstant)
local page = schema.byName[if current == HOME then "Home" else string.sub(current, 6)]
local key, build = current, nil 
if page and page.isHome then
header.show("", {}, 0, page.name)
top = HOME_TOP
build = function(mount)
finder = Home.build(mount, page.sections)
if isFocusWanted then
isFocusWanted = false
finder.focus()
end
end
elseif page then
local index = math.clamp(chosen[page.name] or 1, 1, math.max(#page.sections, 1))
top = header.show(page.label, titles(page), index, page.name, page.tag)
key = `{current}/{index}`
build = function(mount)
local section = page.sections[index]
if section then
Sheet.rows(mount, section.rows)
end
end
end
layout()
window.background.setPage(current == HOME, page ~= nil and page.hasMeteors)
if nav then
nav.select(current)
end
local sheet = stage.show(key, build or function(_mount) end, isInstant, top)
footer.follow(sheet.view)
return sheet
end
function open(id)
current = if id == SEARCH then HOME else id
show()
if id == SEARCH then
if finder then
finder.focus()
else
isFocusWanted = true
end
end
end
local function rebuild()
stage.drop("")
if current ~= "" then
show(true)
end
end
Signal.connect(scope, window.resized, function(_size)
layout()
end)
if nav then
Signal.connect(scope, nav.widened, function(_width)
layout()
end)
end
local refresh = Cleaner.queue(scope, function()
if nav then
nav.rebuild()
end
rebuild()
end)
Signal.connect(scope, schema.changed, function(_page)
if current ~= "" then
refresh()
end
end)
return {
start = function()
if nav then
nav.rebuild()
end
open(ids(schema)[1] or SEARCH)
end,
search = function(query, page)
open(HOME)
if finder then
finder.show(query, page)
end
end,
goTo = function(name, control)
local page = schema.byName[name]
if not page then
return
end
local spot = if control then Locate.find(page, control) else nil
current = idOf(page)
if spot then
chosen[name] = spot.section
local isClosed = false
for _, id in spot.folds do
isClosed = isClosed or not services.settings.openCards[id]
Settings.setOpen(services.settings, id, true)
end
if isClosed then
stage.drop(current)
end
end
local sheet = show()
if spot then
task.delay(Tokens.time.leave * 2, Locate.flash, sheet, spot, control )
end
end,
cycle = function(direction)
local list = ids(schema)
if #list > 0 then
local at = table.find(list, current) or 1
open(list[(at - 1 + direction) % #list + 1])
end
end,
}
end
return table.freeze(Shell)
end
modules["frontend/app/shortcuts"] = function(...)
local import = ...
local Binds = import("backend/binds")
local Flags = import("backend/flags")
local Gamepad = import("backend/gamepad")
local Announce = import("frontend/announce")
local Gate = import("frontend/row/gate")







local Shortcuts = {}
local function trigger(services, host, id)
local control = services.schema.controls[id]
if not control or Gate.isBlocked(services.flags, control) then
return
end
if control.kind == "toggle" then
local flag = control.flag 
local isOn = Flags.get(services.flags, flag) ~= true
Flags.set(services.flags, flag, isOn)
Announce.toggled(services, host, control, isOn)
elseif control.kind == "button" then
task.spawn(control.onClick)
end
end
function Shortcuts.start(scope, services, host, handlers)
Binds.start(scope, services.binds, services.settings, {
onMenu = handlers.toggle,
onEscape = handlers.escape,
onTrigger = function(id)
trigger(services, host, id)
end,
})
Gamepad.start(scope, { root = handlers.root, isOpen = handlers.isOpen, cycle = handlers.cycle })
end
return table.freeze(Shortcuts)
end
modules["frontend/avatar"] = function(...)
local import = ...
local Live = import("backend/live")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local FALLBACK = 3
local HEADSHOT ="rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local Avatar = {}
function Avatar.new(scope, parent, account, size, props)
local root = Gui.frame(nil, { Size = UDim2.fromOffset(size, size) })
for key, value in props or {} do
(root )[key] = value
end
Paint.fill(scope, root, "wing")
Gui.corner(root, Tokens.radius.normal)
local letter = Text.new(scope, root, "", { face = Tokens.text.card.face, size = math.floor(size * 0.42) }, "ink", {
AnchorPoint = Vector2.new(0.5, 0.5),
Position = UDim2.fromScale(0.5, 0.5),
})
local picture = Gui.make("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, root)
Gui.corner(picture, Tokens.radius.normal)
local ticket = 0
local function show(info)
local name = info.name or Live.player().DisplayName
letter.Text = string.upper(string.match(name, utf8.charpattern) or "")
local image = info.picture or string.format(HEADSHOT, Live.player().UserId)
if picture.Image ~= image then
picture.Image = image
end
local hasPicture = image ~= ""
picture.Visible = hasPicture
letter.Visible = not hasPicture or picture.IsLoaded
ticket += 1
local mine = ticket
if hasPicture and not picture.IsLoaded then
task.delay(FALLBACK, function()
if mine == ticket and not scope.closed and not picture.IsLoaded then
letter.Visible = true
end
end)
end
end
Signal.connect(scope, account.changed, show)
show(account.info)
root.Parent = parent
return root
end
return table.freeze(Avatar)
end
modules["frontend/background/aurora"] = function(...)
local import = ...
local Assets = import("backend/assets")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Data = import("frontend/soft/softData")
local Scenes = import("frontend/background/scenes")
local MOST = 6
local STEPS = 30
local DRIFT_X, DRIFT_Y, BREATHE = 0.09, 0.08, 0.1
local PERIOD, SPREAD = 19, 5
local sin, cos, floor = math.sin, math.cos, math.floor
local Aurora = {}
local function toneOf(palette, tone)
if tone == "lift" then
return palette.bg:Lerp(palette.ink, 0.22)
end
return (palette )[tone]
end
function Aurora.new(scope, parent, radius)
local images = {}
local url = Assets.file(Data.glow)
for i = 1, MOST do
local image = Gui.make("ImageLabel", { BackgroundTransparency = 1, Image = url, Visible = false }, parent)
Gui.corner(image, radius)
images[i] = image
end
local spots = {}
local level, shown, isStill = 1, -1, true
local scene = Scenes.of(Theme.current().name)
local function draw(image, spot, x, y, size)
local w, h = spot.w * size, spot.h * size
local left, top = x - w / 2, y - h / 2
local x0, y0 = math.max(left, 0), math.max(top, 0)
local x1, y1 = math.min(left + w, 1), math.min(top + h, 1)
image.Visible = x1 > x0 and y1 > y0 and level > 0
if image.Visible then
image.Position = UDim2.fromScale(x0, y0)
image.Size = UDim2.fromScale(x1 - x0, y1 - y0)
image.ImageRectOffset = Vector2.new((x0 - left) / w, (y0 - top) / h) * Data.glowSize
image.ImageRectSize = Vector2.new((x1 - x0) / w, (y1 - y0) / h) * Data.glowSize
end
end
local function place(now)
for i, image in images do
local spot = spots[i]
if not spot then
image.Visible = false
continue
end
local x, y, size = spot.x, spot.y, 1
if not isStill then
local turn = now * 2 * math.pi / (PERIOD + i * SPREAD) + i * 1.9
x += DRIFT_X * sin(turn)
y += DRIFT_Y * cos(turn * 0.8)
size += BREATHE * sin(turn * 1.3)
end
draw(image, spot, x, y, size)
end
end
local function paint()
local palette = Theme.current()
spots = if palette.isGlass then {} elseif isStill then scene.still else scene.moving
for i, image in images do
local spot = spots[i]
if spot then
image.ImageColor3 = toneOf(palette, spot.tone)
image.ImageTransparency = 1 - spot.alpha * level
end
end
place(shown / STEPS)
end
Theme.paint(scope, function(palette)
scene = Scenes.of(palette.name)
paint()
end)
return {
step = function(now)
local wantsStill = now == 0
local at = floor(now * STEPS)
if wantsStill ~= isStill then
isStill, shown = wantsStill, at
paint()
elseif at ~= shown then
shown = at
place(at / STEPS)
end
end,
setAlpha = function(alpha)
level = alpha
paint()
end,
}
end
return table.freeze(Aurora)
end
modules["frontend/background/frost"] = function(...)
local import = ...
local Assets = import("backend/assets")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Data = import("frontend/soft/softData")
local CORNER_SIZE = 148
local CORNER_ALPHA = 0.42
local BREATHE = 0.06
local DRIFT_HEIGHT = 28
local DRIFT_ALPHA = 0.14
local STEPS = 20
local CORNERS = table.freeze({
table.freeze({ anchor = Vector2.new(1, 0), pos = UDim2.fromScale(1, 0), rot = 90 }),
table.freeze({ anchor = Vector2.new(0, 1), pos = UDim2.fromScale(0, 1), rot = 270 }),
})
local Frost = {}
function Frost.new(scope, parent, radius)
local layer = Gui.frame(parent, { Name = "Frost", Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Visible = false, ZIndex = 2 })
Gui.corner(layer, radius)
local url = nil
local corners = table.create(#CORNERS)
for i, spec in CORNERS do
local corner = Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = "",
AnchorPoint = spec.anchor,
Position = spec.pos,
Size = UDim2.fromOffset(CORNER_SIZE, CORNER_SIZE),
Rotation = spec.rot,
ImageTransparency = 1 - CORNER_ALPHA,
}, layer)
Gui.corner(corner, radius)
corners[i] = corner
end
local mist = Gui.frame(layer, {
AnchorPoint = Vector2.new(0, 1),
Position = UDim2.fromScale(0, 1),
Size = UDim2.new(1, 0, 0, DRIFT_HEIGHT),
BackgroundColor3 = Color3.fromRGB(210, 238, 255),
BackgroundTransparency = 1 - DRIFT_ALPHA,
})
Gui.corner(mist, radius)
Gui.make("UIGradient", {
Rotation = 90,
Transparency = NumberSequence.new({
NumberSequenceKeypoint.new(0, 1),
NumberSequenceKeypoint.new(0.55, 0.55),
NumberSequenceKeypoint.new(1, 0),
}),
}, mist)
local level, shown = 1, -1
local isChristmas = false
local function apply(now)
layer.Visible = isChristmas and level > 0.01
if not layer.Visible then
return
end
if not url then
url = Assets.file(Data.frost)
for _, corner in corners do
corner.Image = url 
end
end
for i, corner in corners do
local pulse = if now > 0 then math.sin(now * 0.7 + i * 1.5) * BREATHE else 0
corner.ImageTransparency = 1 - math.clamp(CORNER_ALPHA + pulse, 0, 1) * level
end
mist.BackgroundTransparency = 1 - DRIFT_ALPHA * level
end
Theme.paint(scope, function(palette)
isChristmas = palette.name == "Christmas" and not palette.isGlass
apply(0)
end)
return {
step = function(now)
if not layer.Visible then
return
end
local at = math.floor(now * STEPS)
if at ~= shown then
shown = at
apply(now)
end
end,
setAlpha = function(alpha)
level = alpha
apply(0)
end,
}
end
return table.freeze(Frost)
end
modules["frontend/background"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Signal = import("backend/signal")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Shown = import("frontend/shown")
local Ribbon = import("frontend/background/ribbon")
local Sky = import("frontend/background/sky")
local Particles = import("frontend/background/particles")
local Aurora = import("frontend/background/aurora")
local Frost = import("frontend/background/frost")
local BEHIND = 0.36
local SHIFT = 0.8
local GLASS = 0.3

local Background = {}
function Background.new(scope, parent, settings, radius)
local root = Gui.frame(parent, { Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, ZIndex = 0 })
Gui.corner(root, radius)
local hasMeteors = false
local sky = Sky.new(scope, root, radius)
local ribbon = Ribbon.new(scope, root, radius)
local aurora = Aurora.new(scope, root, radius)
local frost = Frost.new(scope, root, radius)
local particles = Particles.new(scope, root, function(palette)
return palette.particles
end)
local meteors = Particles.new(scope, root, function(_palette)
return if hasMeteors then "meteors" else nil
end)
local layers = { sky, ribbon, aurora, frost, particles, meteors }
local isMoving = true
local wasStatic = false
local particleAt = 0
local strength = 1
local function opacity()
if Theme.current().isGlass then
return GLASS
end
return if settings.values.isSeeThrough then math.clamp(settings.values.opacity, 0, 1) else 1
end
local function apply()
local solid = opacity()
root.BackgroundTransparency = 1 - solid
ribbon.setAlpha(if isMoving or Theme.current().name == "Default" then strength * solid else 0)
aurora.setAlpha(strength * solid)
frost.setAlpha(solid)
sky.setAlpha(solid)
particles.setAlpha(solid)
meteors.setAlpha(if isMoving then solid else 0)
end
local shift = Motion.value(scope, 1, function(value)
strength = value
apply()
end)
Theme.paint(scope, function(palette)
root.BackgroundColor3 = palette.bg
apply()
end)
Signal.connect(scope, settings.changed, apply)
Shown.loop(scope, root, function(now)
local wanted = settings.values.isAnimated == true and not Motion.isCalm()
if wanted ~= isMoving then
isMoving = wanted
apply()
end
local isStatic = not isMoving or Theme.current().isGlass
if isStatic then
if not wasStatic then
wasStatic = true
for _, layer in layers do
layer.step(0)
end
end
return
end
wasStatic = false
sky.step(now)
ribbon.step(now)
aurora.step(now)
frost.step(now)
if now - particleAt >= 1 / 60 then
particleAt = now
particles.step(now)
meteors.step(now)
end
end)
return {
setPage = function(isHome, wantsMeteors)
hasMeteors = wantsMeteors
Motion.to(shift, if isHome then 1 else BEHIND, SHIFT, "css")
apply()
end,
}
end
return table.freeze(Background)
end
modules["frontend/background/particles"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Soft = import("frontend/soft")


local RECIPES = {
stars = { count = 34, size = { 2, 5 }, speed = Vector2.new(0.002, 0), sway = 0, twinkle = 0.8, alpha = 0.7 },
snow = { count = 30, size = { 3, 7 }, speed = Vector2.new(0.004, 0.045), sway = 0.012, twinkle = 0, alpha = 0.6 },
flakes = { count = 36, size = { 10, 22 }, speed = Vector2.new(0.005, 0.042), sway = 0.018, twinkle = 0.16, alpha = 0.62, spin = 24 },
motes = { count = 22, size = { 4, 10 }, speed = Vector2.new(0.006, -0.018), sway = 0.02, twinkle = 0.4, alpha = 0.45 },
dust = { count = 26, size = { 2, 5 }, speed = Vector2.new(0.016, 0.004), sway = 0.008, twinkle = 0.3, alpha = 0.4 },
orbs = { count = 9, size = { 26, 64 }, speed = Vector2.new(0.01, -0.006), sway = 0.03, twinkle = 0.2, alpha = 0.16 },
meteors = { count = 7, size = { 2, 3 }, speed = Vector2.new(-0.34, 0.2), sway = 0, twinkle = 0, alpha = 0.55 },
}
local STREAK = 26
local Particles = {}
local function emit(scope, parent, recipe, random, wanted)
local isFlake = wanted == "flakes"
local isCrystal = isFlake and random:NextNumber() < 0.64
local size = if isFlake and not isCrystal then random:NextNumber(3, 6) else random:NextNumber(recipe.size[1], recipe.size[2])
local depth = if isCrystal then (size - recipe.size[1]) / math.max(recipe.size[2] - recipe.size[1], 1) else 0.3
local alpha = if isCrystal then recipe.alpha * (0.55 + depth * 0.45) else recipe.alpha * (if isFlake then 0.55 else 1)
local image = if isCrystal then Soft.flake(parent, size, random:NextInteger(1, 3), alpha) else Soft.dot(scope, parent, "ink", size, alpha)
if wanted == "meteors" then
image.Size = UDim2.fromOffset(size * STREAK, size)
image.Rotation = math.deg(math.atan2(recipe.speed.Y, recipe.speed.X))
end
Cleaner.add(scope, image)
local spin = if isCrystal and recipe.spin then random:NextNumber(-recipe.spin, recipe.spin) else 0
return {
image = image,
x = random:NextNumber(),
y = random:NextNumber(),
size = size,
pace = if isCrystal then 0.65 + depth * 0.75 else random:NextNumber(0.5, 1.4),
phase = random:NextNumber(0, 6.28),
spin = spin,
alpha = alpha,
}
end
function Particles.new(scope, parent, kind)
local layer = Gui.frame(parent, { Size = UDim2.fromScale(1, 1), ClipsDescendants = true })
local motes = {}
local own = Cleaner.new(scope)
local current = nil
local level = 1
local function place(mote, recipe, time)
local x = (mote.x + recipe.speed.X * mote.pace * time + recipe.sway * math.sin(time * 0.7 + mote.phase)) % 1
local y = (mote.y + recipe.speed.Y * mote.pace * time) % 1
mote.image.Position = UDim2.fromScale(x, y)
if mote.spin ~= 0 then
mote.image.Rotation = (mote.phase * 57.3 + mote.spin * time) % 360
end
local shine = 1 - recipe.twinkle * (0.5 + 0.5 * math.sin(time * mote.pace * 1.7 + mote.phase))
mote.image.ImageTransparency = 1 - mote.alpha * shine * level
end
local function rebuild(wanted)
if wanted == current then
return
end
current = wanted
Cleaner.destroy(own)
own = Cleaner.new(scope)
table.clear(motes)
local recipe = if wanted then RECIPES[wanted] else nil
if recipe then
local random = Random.new(7)
for _ = 1, recipe.count do
local mote = emit(own, layer, recipe, random, wanted )
table.insert(motes, mote)
place(mote, recipe, 0)
end
end
end
Theme.paint(scope, function(palette)
rebuild(kind(palette))
end)
return {
step = function(now)
rebuild(kind(Theme.current()))
local recipe = if current then RECIPES[current] else nil
if recipe and not Motion.isCalm() then
for _, mote in motes do
place(mote, recipe, now)
end
end
end,
setAlpha = function(alpha)
level = alpha
local recipe = if current then RECIPES[current] else nil
if recipe then
for _, mote in motes do
place(mote, recipe, os.clock())
end
end
end,
}
end
return table.freeze(Particles)
end
modules["frontend/background/ribbon"] = function(...)
local import = ...
local Assets = import("backend/assets")
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Data = import("frontend/background/ribbonData")
local LOOP = 14
local STEPS = 120
local COVER_SOLID = 1

local Ribbon = {}
local function sheet(parent, radius)
local image = Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Size = UDim2.fromScale(1, 1),
ImageRectSize = Data.view,
}, parent)
Gui.corner(image, radius)
return image
end
function Ribbon.new(scope, parent, radius)
local first, second = sheet(parent, radius), sheet(parent, radius)
local frame, share, alpha, cover = -1, 0, 1, COVER_SOLID
local function offset(index)
local at = index % Data.count
return Data.cell * Vector2.new(at % Data.columns, at // Data.columns) + Data.bleed
end
local function fade()
local lower = 1 - cover * alpha * share
first.ImageTransparency = 1 - if lower > 0 then alpha * (1 - share) / lower else 1
second.ImageTransparency = 1 - alpha * share
end
Theme.paint(scope, function(palette)
local isBrand = palette.name == "Default"
first.Visible = isBrand
second.Visible = isBrand
if not isBrand then
return
end
local url = Assets.file(Data.color)
for _, image in { first, second } do
image.Image = url
image.ImageColor3 = Color3.new(1, 1, 1)
end
cover = COVER_SOLID
fade()
end)
return {
step = function(now)
local at = if Motion.isCalm() then 0 else now % LOOP / LOOP * Data.count
local index = math.floor(at)
local blend = math.floor((at - index) * STEPS) / STEPS
if index ~= frame then
frame = index
first.ImageRectOffset = offset(index)
second.ImageRectOffset = offset(index + 1)
share = -1
end
if blend ~= share then
share = blend
fade()
end
end,
setAlpha = function(wanted)
alpha = wanted
fade()
end,
}
end
return table.freeze(Ribbon)
end
modules["frontend/background/ribbonData"] = function(...)
return table.freeze({
color = { name = "ribbon-fecb8a89.png", data = "" },
cell = Vector2.new(204, 141),
view = Vector2.new(200, 137),
bleed = Vector2.new(2, 2),
columns = 5,
count = 20,
})
end
modules["frontend/background/scenes"] = function(...)



local function spot(x, y, w, h, tone, alpha)
return table.freeze({ x = x, y = y, w = w, h = h, tone = tone, alpha = alpha })
end
local function scene(moving, still)
return table.freeze({ moving = moving, still = still })
end
local BLOOM = scene({
spot(0.18, 0.2, 0.9, 1.1, "pink", 0.2),
spot(0.82, 0.78, 1.0, 1.1, "rimHead", 0.16),
spot(0.62, 0.3, 0.55, 0.7, "wing", 0.3),
spot(0.34, 0.88, 0.7, 0.6, "pink", 0.14),
}, {
spot(0.94, 0.04, 1.1, 1.3, "pink", 0.24),
spot(0.04, 0.98, 1.0, 1.1, "wing", 0.34),
spot(0.86, 0.1, 0.4, 0.45, "rimHead", 0.16),
})
local SCENES = {
["Default"] = scene({}, {}),
["Christmas"] = scene({
spot(0.14, 0.16, 0.95, 1.05, "wing", 0.34),
spot(0.86, 0.84, 1.05, 1.0, "wing", 0.28),
spot(0.76, 0.18, 0.8, 0.85, "pink", 0.15),
spot(0.26, 0.88, 0.85, 0.65, "rimHead", 0.12),
}, {
spot(0.06, 0.04, 1.0, 1.1, "wing", 0.36),
spot(0.92, 0.08, 0.85, 0.9, "pink", 0.17),
spot(0.88, 0.96, 1.05, 0.95, "wing", 0.3),
spot(0.16, 0.98, 0.95, 0.65, "rimHead", 0.14),
}),
["Midnight Steel"] = scene({
spot(0.2, 0.12, 0.8, 0.9, "pink", 0.17),
spot(0.52, 0.5, 0.6, 0.5, "rimHead", 0.1),
spot(0.84, 0.9, 0.9, 0.9, "pink", 0.17),
spot(0.86, 0.2, 0.6, 0.7, "wing", 0.28),
}, {
spot(0.04, 0.0, 0.7, 0.8, "rimHead", 0.17),
spot(0.24, 0.22, 0.6, 0.6, "pink", 0.14),
spot(0.46, 0.46, 0.55, 0.5, "pink", 0.11),
spot(0.7, 0.7, 0.6, 0.6, "wing", 0.24),
spot(0.96, 0.98, 0.8, 0.9, "pink", 0.2),
}),
["Deep Ocean"] = scene({
spot(0.3, 0.98, 1.3, 0.8, "pink", 0.22),
spot(0.78, 0.86, 1.1, 0.55, "rimHead", 0.13),
spot(0.6, 1.04, 1.5, 0.6, "wing", 0.4),
spot(0.24, 0.04, 0.7, 0.6, "wing", 0.2),
}, {
spot(0.5, 1.16, 1.9, 0.95, "wing", 0.55),
spot(0.28, 0.98, 1.2, 0.34, "pink", 0.22),
spot(0.74, 0.86, 1.1, 0.24, "rimHead", 0.14),
spot(0.46, 0.74, 1.0, 0.16, "pink", 0.1),
spot(0.82, 0.0, 0.7, 0.7, "pink", 0.12),
}),
["Midnight Galaxy"] = scene({
spot(0.22, 0.72, 0.8, 0.8, "pink", 0.2),
spot(0.5, 0.48, 0.7, 0.6, "wing", 0.34),
spot(0.78, 0.24, 0.8, 0.8, "rimHead", 0.14),
spot(0.86, 0.84, 0.6, 0.6, "pink", 0.11),
}, {
spot(0.08, 0.92, 0.7, 0.7, "pink", 0.18),
spot(0.3, 0.72, 0.55, 0.5, "wing", 0.36),
spot(0.5, 0.52, 0.6, 0.5, "pink", 0.17),
spot(0.68, 0.34, 0.55, 0.45, "rimHead", 0.17),
spot(0.9, 0.12, 0.7, 0.7, "pink", 0.15),
spot(0.52, 0.5, 0.2, 0.2, "rimHead", 0.16),
}),
["Arctic Ice"] = scene({
spot(0.2, 0.02, 0.5, 1.2, "pink", 0.15),
spot(0.48, 0.0, 0.4, 1.0, "rimHead", 0.1),
spot(0.78, 0.04, 0.55, 1.3, "wing", 0.3),
spot(0.5, 1.08, 1.5, 0.5, "pink", 0.12),
}, {
spot(0.14, -0.02, 0.26, 1.2, "pink", 0.17),
spot(0.34, -0.02, 0.22, 0.85, "rimHead", 0.12),
spot(0.58, -0.02, 0.3, 1.45, "wing", 0.32),
spot(0.8, -0.02, 0.2, 0.95, "pink", 0.14),
spot(0.5, -0.06, 1.7, 0.5, "rimHead", 0.14),
spot(0.5, 1.1, 1.6, 0.45, "wing", 0.3),
}),
["Black Hole"] = scene({
spot(0.82, 0.3, 0.7, 0.9, "pink", 0.18),
spot(0.74, 0.62, 0.8, 0.7, "rimHead", 0.15),
spot(0.2, 0.84, 0.8, 0.7, "wing", 0.2),
spot(0.92, 0.5, 0.4, 0.5, "pink", 0.2),
}, {
spot(0.5, 1.22, 1.7, 1.0, "wing", 0.5),
spot(0.5, 1.06, 1.0, 0.42, "pink", 0.3),
spot(0.5, 1.0, 0.45, 0.18, "pink", 0.24),
spot(0.86, 0.02, 0.8, 0.8, "rimHead", 0.16),
spot(0.1, 0.1, 0.6, 0.6, "rimHead", 0.08),
}),
["Ink Wash"] = scene({
spot(0.3, 0.2, 1.2, 0.5, "lift", 0.3),
spot(0.7, 0.58, 1.1, 0.4, "pink", 0.07),
spot(0.4, 0.9, 1.3, 0.55, "rimHead", 0.09),
spot(0.86, 0.12, 0.5, 0.55, "pink", 0.06),
}, {
spot(0.36, 1.06, 1.7, 0.55, "lift", 0.55),
spot(0.7, 0.84, 1.2, 0.2, "rimHead", 0.11),
spot(0.22, 0.7, 0.9, 0.13, "pink", 0.08),
spot(0.84, 0.18, 0.34, 0.45, "pink", 0.16),
}),
["Dark"] = scene({
spot(0.28, 0.0, 1.1, 1.0, "lift", 0.45),
spot(0.76, 0.96, 1.0, 0.9, "wing", 0.14),
spot(0.7, 0.3, 0.6, 0.6, "pink", 0.035),
}, {
spot(0.5, -0.1, 1.5, 1.2, "lift", 0.6),
spot(0.5, -0.04, 0.6, 0.45, "pink", 0.07),
spot(0.5, 1.14, 1.4, 0.5, "wing", 0.14),
}),
["Light"] = scene({
spot(0.14, 0.14, 0.9, 1.0, "pink", 0.11),
spot(0.86, 0.82, 1.0, 1.0, "wing", 0.1),
spot(0.7, 0.14, 0.6, 0.7, "pink", 0.06),
}, {
spot(0.96, 0.02, 1.0, 1.2, "pink", 0.14),
spot(0.02, 1.0, 1.0, 1.1, "wing", 0.1),
spot(0.5, 1.14, 1.4, 0.5, "pink", 0.07),
}),
}
local Scenes = {}
function Scenes.of(name)
return SCENES[name] or BLOOM
end
return table.freeze(Scenes)
end
modules["frontend/background/sky"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local PERIODS = 2
local POINTS = 17
local DRIFT = 26
local SWING = 25
local SWING_TIME = 41
local STEPS = 600
local TINT = 0.55
local sin, cos, floor, rad = math.sin, math.cos, math.floor, math.rad
local Sky = {}
local function ring(colors)
local points = {}
for i = 0, POINTS - 1 do
local at = i / (POINTS - 1) * PERIODS % 1 * #colors
local index = floor(at)
local from, to = colors[index % #colors + 1], colors[(index + 1) % #colors + 1]
table.insert(points, ColorSequenceKeypoint.new(i / (POINTS - 1), from:Lerp(to, at - index)))
end
return ColorSequence.new(points)
end
function Sky.new(scope, parent, radius)
local layer = Gui.frame(parent, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false })
Gui.corner(layer, radius)
local gradient = Gui.make("UIGradient", {}, layer)
local shown = -1
Theme.paint(scope, function(palette)
local hasSky = #palette.sky > 1 and palette.isGlass
layer.Visible = hasSky
if hasSky then
gradient.Color = ring(palette.sky)
end
end)
return {
step = function(now)
if not layer.Visible then
return
end
local at = if Motion.isCalm() then 0 else floor(now % DRIFT / DRIFT * STEPS)
if at ~= shown then
shown = at
local turn = 90 + SWING * sin(now / SWING_TIME * 2 * math.pi)
local radians = rad(turn)
gradient.Rotation = turn
gradient.Offset = Vector2.new(cos(radians), sin(radians)) * (-at / STEPS / PERIODS)
end
end,
setAlpha = function(alpha)
layer.BackgroundTransparency = 1 - alpha * TINT
end,
}
end
return table.freeze(Sky)
end
modules["frontend/bird/artData"] = function(...)
return table.freeze({
cycle = 3.4,
aspect = 1.12651,
pivot = Vector2.new(0.63256, 0.68359),
wing = { name = "bird-wing-97a63f94.png", data = "" },
body = { name = "bird-body-316e95dd.png", data = "" },
xmasWing = { name = "bird-xmas-wing-6ac89354.png", data = "" },
xmasBody = { name = "bird-xmas-body-5d316837.png", data = "" },
lines = { name = "bird-lines-769629a6.png", data = "" },
lineCell = Vector2.new(128, 144),
lineColumns = 8,
lineCount = 48,
lineFrom = 0.17,
lineTo = 0.95,
wingOpacity = table.freeze({ 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.972, 0.867, 0.653, 0.392, 0.199, 0.086, 0.026, 0.002, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.024, 0.113, 0.297, 0.543, 0.746, 0.877, 0.952, 0.989, 1, 1, 1, 1, 1, 1, 1 }),
wingTurn = table.freeze({ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.221, 1.065, 2.78, 4.867, 6.404, 7.316, 7.796, 7.985, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 7.2, 5.529, 3.737, 2.207, 1.075, 0.338, -0.078, -0.264, -0.307, -0.273, -0.208, -0.104, -0.041, -0.01, 0 }),
bodyOpacity = table.freeze({ 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0.994, 0.947, 0.836, 0.646, 0.425, 0.247, 0.129, 0.057, 0.018, 0.001, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.004, 0.029, 0.085, 0.184, 0.329, 0.498, 0.654, 0.775, 0.863, 0.923, 0.963, 0.987, 0.998, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }),
})
end
modules["frontend/bird"] = function(...)
local import = ...
local Assets = import("backend/assets")
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Color = import("shared/color")
local Gui = import("shared/gui")
local Art = import("frontend/bird/artData")
local BRIGHT = 0.5

local Bird = {}
local function sample(values, time)
local at = time * (#values - 1)
local index = math.floor(at)
local low = values[index + 1]
local high = values[math.min(index + 2, #values)]
return low + (high - low) * (at - index)
end
local function art(parent, image, order)
return Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = image,
AnchorPoint = Vector2.new(0.5, 0.5),
Position = UDim2.fromScale(0.5, 0.5),
Size = UDim2.fromScale(1, 1),
ZIndex = order,
}, parent)
end
function Bird.new(scope, parent, width, props)
local height = width * Art.aspect
local root = Gui.frame(nil, { Size = UDim2.fromOffset(width, height) })
for key, value in props or {} do
(root )[key] = value
end
local wing = art(root, "", 1)
local body = art(root, "", 2)
local lines = art(root, Assets.file(Art.lines), 3)
lines.ImageRectSize = Art.lineCell
lines.Visible = false
local pivot = Art.pivot * Vector2.new(width, height)
local arm = Vector2.new(width, height) / 2 - pivot
local function draw(time)
local turn = math.rad(sample(Art.wingTurn, time))
local cos, sin = math.cos(turn), math.sin(turn)
local centre = pivot + Vector2.new(arm.X * cos - arm.Y * sin, arm.X * sin + arm.Y * cos)
wing.Position = UDim2.fromOffset(centre.X, centre.Y)
wing.Rotation = math.deg(turn)
wing.ImageTransparency = 1 - sample(Art.wingOpacity, time)
body.ImageTransparency = 1 - sample(Art.bodyOpacity, time)
local isDrawing = time >= Art.lineFrom and time <= Art.lineTo
lines.Visible = isDrawing
if isDrawing then
local index = math.floor((time - Art.lineFrom) / (Art.lineTo - Art.lineFrom) * (Art.lineCount - 1) + 0.5)
lines.ImageRectOffset = Art.lineCell * Vector2.new(index % Art.lineColumns, index // Art.lineColumns)
end
end
local time = Motion.value(scope, 1, draw)
Theme.paint(scope, function(palette)
local isChristmas = palette.name == "Christmas"
wing.Image = Assets.file(if isChristmas then Art.xmasWing else Art.wing)
body.Image = Assets.file(if isChristmas then Art.xmasBody else Art.body)
local tint = if Color.luminance(palette.bg) > BRIGHT then palette.ink else Color3.new(1, 1, 1)
body.ImageColor3 = if isChristmas then Color3.new(1, 1, 1) else tint
lines.ImageColor3 = tint
end)
root.Parent = parent
return {
root = root,
play = function()
if not time.isRunning and not Motion.isCalm() then
Motion.set(time, 0)
Motion.to(time, 1, Art.cycle, "linear")
end
end,
}
end
return table.freeze(Bird)
end
modules["frontend/blur"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Theme = import("backend/theme")
local Env = import("backend/env")
local Motion = import("backend/motion")
local Signal = import("backend/signal")
local Tokens = import("shared/tokens")
local REG = "_rt"
local STRENGTH = 14
local function store()
local box = Env.globals[REG]
if type(box) ~= "table" then
box = {}
Env.globals[REG] = box
end
return box
end

local Blur = {}
function Blur.new(scope, settings, shown)
local lighting = Env.service("Lighting")
local http = (Env.service("HttpService")) 
local box = store()
if typeof(box.b) == "Instance" then
pcall(box.b.Destroy, box.b)
box.b = nil
end
local effectName = http:GenerateGUID(false)
local effect = nil
local isShown = false
local fade = Motion.value(scope, 0, function(value)
local current = effect
if current then
current.Size = STRENGTH * value
end
end)
local function isWanted()
return isShown and settings.values.blur == true and not settings.values.lowEnd and not Theme.current().isGlass
end
local function release()
local current = effect
if current and not isWanted() then
effect = nil
if box.b == current then
box.b = nil
end
current:Destroy()
end
end
local function apply()
if isWanted() then
if not effect then
local created = Instance.new("BlurEffect")
created.Name = effectName
created.Size = 0
created.Parent = lighting
effect = created
box.b = created
end
Motion.to(fade, 1, Tokens.time.menu, "expoOut")
else
Motion.to(fade, 0, Tokens.time.leave, "sine", nil, release)
end
end
local function set(value)
isShown = value
apply()
end
Signal.connect(scope, shown, set)
Theme.paint(scope, function(_palette)
apply()
end)
Signal.connect(scope, settings.changed, function(key)
if key == "blur" or key == "lowEnd" then
apply()
end
end)
Cleaner.add(scope, function()
isShown = false
release()
end)
return { set = set }
end
return table.freeze(Blur)
end
modules["frontend/button"] = function(...)
local import = ...
local Schema = import("backend/schema")
local Gui = import("shared/gui")
local Action = import("frontend/action")
local Keybind = import("frontend/keybind")
local Row = import("frontend/row")
local View = import("frontend/view")
local Gate = import("frontend/row/gate")
local WIDTH = 84
local SIDE = 12
local Button = {}
local function wire(mount, control, action, caption)
View.watch(mount.view, function()
action.setLabel(View.read(caption))
local active = control.active
action.setPrimary(active ~= nil and active())
end)
action.root.Activated:Connect(function()
task.spawn(control.onClick)
View.refresh(mount.view)
end)
end
local function wide(mount, control)
local holder = Gui.frame(mount.parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = mount.order })
local body = Gui.frame(holder, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
Gui.padding(body, 4, SIDE)
Gui.row(body, 7)
local main = Gui.frame(body, { Size = UDim2.fromOffset(0, 28), LayoutOrder = 1 })
Gui.make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, main)
wire(mount, control, Action.new(mount.view.scope, main, { label = "", isFull = true }), control.label or control.name)
local bind = Schema.bindId(control)
if bind and not control.locked then
Keybind.option(mount, body, bind, 2)
end
Gate.apply(mount, holder, control)
return holder
end
function Button.render(mount, control)
if control.label == nil or control.name == nil then
return wide(mount, control)
end
local row = Row.new(mount, control, { bind = Schema.bindId(control) })
local action = Action.new(mount.view.scope, row.slot, { label = "", order = 4, least = WIDTH })
wire(mount, control, action, control.label)
row.root.Activated:Connect(function()
task.spawn(control.onClick)
View.refresh(mount.view)
end)
return row.root
end
return table.freeze(Button)
end
modules["frontend/cards/card"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Flags = import("backend/flags")
local Schema = import("backend/schema")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Fold = import("frontend/fold")
local Hover = import("frontend/hover")
local Keybind = import("frontend/keybind")
local Paint = import("frontend/paint")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local Toggle = import("frontend/toggle")
local View = import("frontend/view")
local Gate = import("frontend/row/gate")
local SIDE = 12
local FOOT = 8
local PADDING = 10
local WORDS_LEAST = 130
local SHADE = 0.55
local SHADE_TIME = 0.25
local SHADE_LAYER = 5
local Card = {}
local function head(mount, parent, card)
local scope = mount.view.scope
local holder = Gui.frame(parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
local press = Gui.button(holder, { Size = UDim2.fromScale(1, 1), Selectable = false })
local body = Gui.frame(holder, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
Gui.padding(body, PADDING, SIDE)
Gui.row(body, Tokens.space.snug).Wraps = true
local words = Gui.stack(body, 2, { Size = UDim2.fromOffset(WORDS_LEAST, 0), LayoutOrder = 1 })
Gui.make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, words)
Text.paragraph(scope, words, card.title, Tokens.text.card, "ink", { LayoutOrder = 1 })
if card.text then
Text.paragraph(scope, words, card.text, Tokens.text.detail, "faint", { LayoutOrder = 2 })
end
local master = card.master
if not master then
return
end
local slot = Gui.frame(body, { AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2 })
Gui.row(slot, Tokens.space.snug, Enum.HorizontalAlignment.Right)
local bind = Schema.bindId(master)
if bind and not master.locked then
Keybind.option(mount, slot, bind, 1)
end
Toggle.box(mount, master, press, slot, 2)
if master.locked then
Text.paragraph(scope, words, master.locked, Tokens.text.note, "pink", { LayoutOrder = 3 })
end
Gate.apply(mount, holder, master, Tokens.radius.large)
end
local function shade(mount, parent, master)
local scope = mount.view.scope
local cover = Gui.frame(parent, { Size = UDim2.fromScale(1, 1), ZIndex = SHADE_LAYER, Visible = false })
Gui.corner(cover, Tokens.radius.large)
local function isOff()
local flag = master.flag
return flag ~= nil and (Gate.isOff(mount.services.flags, master) or Flags.get(mount.services.flags, flag) ~= true)
end
local locks = {}
local fade = Paint.driven(scope, if isOff() then 1 else 0, function(share, palette)
cover.BackgroundColor3 = palette.solid
cover.BackgroundTransparency = 1 - share * SHADE * (if palette.isGlass then palette.veil else 1)
cover.Visible = share > 0.01
end)
View.watch(mount.view, function()
for _, lock in locks do
lock(isOff())
end
Motion.to(fade, if isOff() then 1 else 0, SHADE_TIME, "ease")
end)
return function(area, content)
local blocker = Gui.button(area, { Size = UDim2.fromScale(1, 1), ZIndex = SHADE_LAYER, Active = true, Selectable = false })
local seal = Gate.seal(scope, content)
local function lock(isLocked)
blocker.Visible = isLocked
seal(isLocked)
end
lock(isOff())
table.insert(locks, lock)
end
end
function Card.new(mount, parent, card, order)
local scope = mount.view.scope
local block = View.block(mount.view, parent, order)
local surface = Surface.card(scope, block)
Gui.column(surface.frame)
Hover.outline(scope, surface.frame, surface.stroke)
head(mount, surface.frame, card)
if #card.controls > 0 or #card.advanced > 0 then
local lower = Gui.frame(surface.frame, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
local options = Gui.stack(lower, 0)
local lock = if card.master then shade(mount, lower, card.master) else nil
if #card.controls > 0 then
local area = Gui.frame(options, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2 })
local rows = Gui.stack(area, 0)
for i, control in card.controls do
mount.render(View.within(mount, rows, "card", i), control)
end
if #card.advanced == 0 and card.controls[#card.controls].kind == "button" then
Gui.make("UIPadding", { PaddingBottom = UDim.new(0, FOOT) }, rows)
end
if lock then
lock(area, rows)
end
end
if #card.advanced > 0 then
Fold.new(mount, options, {
id = Fold.cardId(card.title),
isFlush = true,
title = "Advanced",
count = #card.advanced,
isOpen = card.isOpen,
order = 3,
build = function(body)
for i, control in card.advanced do
mount.render(View.within(mount, body, "card", i), control)
end
if lock then
lock(body.Parent , body)
end
end,
})
end
end
if card.master and card.master.flag then
mount.view.roots[card.master] = block
end
end
return table.freeze(Card)
end
modules["frontend/cards"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Columns = import("frontend/columns")
local Card = import("frontend/cards/card")
local View = import("frontend/view")
local LEAST = 340
local Cards = {}
local function weight(card)
return 2 + #card.controls + (if #card.advanced > 0 then 1 else 0)
end
function Cards.render(mount, control)
local root = Gui.frame(nil, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = mount.order })
local most = math.max(control.columns, 1)
local width = (mount.width - Tokens.space.gap * (Columns.fit(mount.width, LEAST, most, Tokens.space.gap) - 1)) / Columns.fit(mount.width, LEAST, most, Tokens.space.gap)
local items = {}
local weights = {}
for i, card in control.items do
local item = Gui.stack(nil, 0)
Card.new(View.within(mount, item, nil, 0, width), item, card, i)
items[i] = item
weights[i] = weight(card)
end
Columns.flow(mount.view.scope, root, most, LEAST, Tokens.space.gap, items, if control.pack then weights else nil, mount.width)
root.Parent = mount.parent
return root
end
return table.freeze(Cards)
end
end)()
end
do
(function()
modules["frontend/checkbox"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Press = import("frontend/press")
local Tick = import("frontend/checkbox/tick")

local Checkbox = {}
function Checkbox.new(scope, parent, order)
local size = Tokens.size.checkbox
local root = Gui.button(parent, { Size = UDim2.fromOffset(size, size), LayoutOrder = order or 0 })
local box = Gui.frame(root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) })
Gui.corner(box, Tokens.radius.small)
local edge = Gui.stroke(box)
local tick = Tick.new(scope, box)
local hover = nil
local fill = nil
local function draw(palette)
local over = if hover then hover.current else 0
local on = if fill then fill.current else 0
local off = palette.off:Lerp(palette.offHover, over)
box.BackgroundColor3 = off:Lerp(palette.wing:Lerp(palette.wingHover, over), on)
box.BackgroundTransparency = 0
edge.Color = palette.ink
local alpha = Tokens.alpha.checkEdge + (Tokens.alpha.checkEdgeHover - Tokens.alpha.checkEdge) * over
edge.Transparency = 1 - alpha * (1 - on)
end
hover = Hover.driven(scope, root, function(_share, palette)
draw(palette)
end)
fill = Paint.driven(scope, 0, function(_share, palette)
draw(palette)
end)
Press.driven(scope, root, box, function() end)
local state = nil
return {
root = root,
set = function(isOn, isInstant)
if isOn == state then
return
end
local isFirst = state == nil
state = isOn
local tween = fill 
if isFirst or isInstant then
Motion.set(tween, if isOn then 1 else 0)
tick.set(isOn, true)
else
Motion.to(tween, if isOn then 1 else 0, Tokens.time.fade, "css")
tick.set(isOn, false)
end
draw(Theme.current())
end,
}
end
return table.freeze(Checkbox)
end
modules["frontend/checkbox/tick"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local POINTS = { Vector2.new(5.4, 10.6), Vector2.new(8.6, 13.8), Vector2.new(14.8, 6.6) }
local THICKNESS = 2


local Tick = {}
function Tick.new(scope, parent)
local strokes = {}
local total = 0
for i = 1, #POINTS - 1 do
local from, to = POINTS[i], POINTS[i + 1]
local along = to - from
local line = Gui.frame(parent, { AnchorPoint = Vector2.new(0.5, 0.5), Rotation = math.deg(math.atan2(along.Y, along.X)), ZIndex = 2 })
Paint.fill(scope, line, "ink")
Gui.corner(line, Tokens.radius.round)
table.insert(strokes, { line = line, from = from, along = along.Unit, length = along.Magnitude, before = total })
total += along.Magnitude
end
local drawn = Motion.value(scope, 0, function(share)
local reach = share * total
for _, stroke in strokes do
local length = math.clamp(reach - stroke.before, 0, stroke.length)
local middle = stroke.from + stroke.along * (length / 2)
stroke.line.Visible = length > 0.05
stroke.line.Position = UDim2.fromOffset(middle.X, middle.Y)
stroke.line.Size = UDim2.fromOffset(length + THICKNESS * 0.7, THICKNESS)
end
end)
return {
set = function(isOn, isInstant)
if isInstant then
Motion.set(drawn, if isOn then 1 else 0)
elseif isOn then
Motion.to(drawn, 1, Tokens.time.tick, "ease", if drawn.current > 0.001 then nil else Tokens.time.tickDelay)
else
Motion.to(drawn, 0, Tokens.time.press, "css")
end
end,
}
end
return table.freeze(Tick)
end
modules["frontend/chips/chip"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Motion = import("backend/motion")
local Schema = import("backend/schema")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Announce = import("frontend/announce")
local Hover = import("frontend/hover")
local Keybind = import("frontend/keybind")
local Paint = import("frontend/paint")
local Press = import("frontend/press")
local Text = import("frontend/text")
local View = import("frontend/view")
local Gate = import("frontend/row/gate")
local HEIGHT = 26
local SIDE = 11
local Chip = {}
local function caption(mount, chip, bind)
local name = chip.short or View.read(chip.toggle.name)
local key = if bind then Keybind.text(mount, bind, "") else ""
return if key == "" then name else `{name} · {key}`
end
local function isBlocked(mount, chip)
for _, flag in chip.requires or {} do
if Flags.get(mount.services.flags, flag) ~= true then
return true
end
end
return Gate.isOff(mount.services.flags, chip.toggle)
end
function Chip.new(mount, parent, chip, order)
local view, services = mount.view, mount.services
local scope, flag = view.scope, chip.toggle.flag 
local bind = Schema.bindId(chip.toggle)
local root = Gui.button(parent, { Size = UDim2.fromOffset(0, HEIGHT), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
local back = Press.back(root, Tokens.radius.small)
local face = Gui.frame(root, { Size = UDim2.fromOffset(0, HEIGHT), AutomaticSize = Enum.AutomaticSize.X })
Gui.padding(face, 0, SIDE)
local label = Text.new(scope, face, "", Tokens.text.button, "ink", { Position = UDim2.fromScale(0, 0.5), AnchorPoint = Vector2.new(0, 0.5) })
local edge = Paint.edge(scope, back, "ink")
local hover = nil
local fill = nil
local press = nil
local isDim = false
local function draw(_share, palette)
local over = if hover then hover.current else 0
local on = if fill then fill.current else 0
back.BackgroundColor3 = palette.ink:Lerp(palette.wing:Lerp(palette.wingHover, over), on)
local ghost = Tokens.alpha.ghost + (Tokens.alpha.ghostHover - Tokens.alpha.ghost) * over
back.BackgroundTransparency = 1 - (ghost + (1 - ghost) * on)
edge.Transparency = 1 - Tokens.alpha.line * (1 - on)
label.TextColor3 = palette.dim:Lerp(palette.ink, math.max(on, over))
label.TextTransparency = Press.fade(if isDim then 1 - Tokens.alpha.disabled else 0, if press then press.current else 0)
end
hover = Hover.driven(scope, root, draw)
fill = Paint.driven(scope, if Flags.get(services.flags, flag) == true then 1 else 0, draw)
press = Press.driven(scope, root, back, draw)
View.watch(view, function()
local text = caption(mount, chip, bind)
if label.Text ~= text then
label.Text = text
end
Motion.to(fill , if Flags.get(services.flags, flag) == true then 1 else 0, Tokens.time.fade, "css")
local blocked = isBlocked(mount, chip)
if blocked ~= isDim then
isDim = blocked
draw(0, Theme.current())
end
end)
root.Activated:Connect(function()
if not isDim then
local isOn = Flags.get(services.flags, flag) ~= true
Flags.set(services.flags, flag, isOn)
Announce.toggled(mount.services, mount.host, chip.toggle, isOn)
end
end)
if bind then
root.MouseButton2Click:Connect(function()
Keybind.capture(mount, bind)
end)
end
view.roots[chip.toggle] = root
end
return table.freeze(Chip)
end
modules["frontend/chips"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Chip = import("frontend/chips/chip")
local SIDE = 12
local PADDING = 6
local Chips = {}
function Chips.render(mount, control)
local holder = Gui.frame(mount.parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = mount.order })
Gui.padding(holder, PADDING, SIDE)
local layout = Gui.row(holder, Tokens.space.snug)
layout.Wraps = true
for i, chip in control.items do
Chip.new(mount, holder, chip, i)
end
return holder
end
return table.freeze(Chips)
end
modules["frontend/choice"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Announce = import("frontend/announce")
local Columns = import("frontend/columns")
local Gui = import("shared/gui")
local Dropdown = import("frontend/dropdown")
local Row = import("frontend/row")
local Segment = import("frontend/segment")
local View = import("frontend/view")
local MOST = 3
local LONGEST = 10
local ROOM = 24
local Choice = {}
local function isShort(values)
if #values < 2 or #values > MOST then
return false
end
for _, value in values do
if #value > LONGEST then
return false
end
end
return true
end
function Choice.render(mount, control)
local view, flags, flag = mount.view, mount.services.flags, control.flag 
local row = Row.new(mount, control)
local source = control.values
local function values()
return if type(source) == "function" then source() else source
end
local function read()
return tostring(Flags.get(flags, flag))
end
local function pick(value)
if value ~= read() then
Flags.set(flags, flag, value)
Announce.picked(mount.services, mount.host, control, value)
View.refresh(view)
end
end
local isSegmented = control.kind == "segment" or control.segmented
if isSegmented == nil then
isSegmented = type(source) == "table" and isShort(source)
end
local function dropdown(parent)
Dropdown.new(mount, parent, { values = values, read = read, pick = pick, order = 4 })
end
if isSegmented then
local list = values()
local segment = Segment.new(view.scope, row.slot, {
labels = list,
order = 4,
onPick = function(index)
pick(list[index])
end,
})
local spare = Gui.frame(row.slot, { Size = UDim2.new(), AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 4, Visible = false })
dropdown(spare)
Columns.watch(view.scope, row.root, function(width)
local isRoomy = Segment.width(list) <= width - ROOM
segment.root.Visible = isRoomy
spare.Visible = not isRoomy
end)
View.watch(view, function()
segment.select(table.find(list, read()) or 0)
end)
else
dropdown(row.slot)
end
return row.root
end
return table.freeze(Choice)
end
modules["frontend/circle"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Press = import("frontend/press")
local Icons = import("frontend/icons")
local SIZE = 26
local ICON = 14
local MARGIN = 15
local FLAT_SIZE = 28
local FLAT_ICON = 16
local Circle = {}
Circle.size = SIZE
Circle.margin = MARGIN
local function build(scope, parent, icon, onClick, props, size, glyph, rest, radius)
local button = Gui.button(parent, { Size = UDim2.fromOffset(size, size) })
for key, value in props or {} do
(button )[key] = value
end
local back = Press.back(button, radius)
local edge = if rest > 0 then Gui.stroke(back, 1, Color3.new(1, 1, 1), 1) else nil
local image = Icons.new(scope, button, icon, "dim", glyph, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
Hover.driven(scope, button, function(share, palette)
local isFrosted = rest > 0 and palette.name == "Christmas" and not palette.isGlass
if isFrosted then
back.BackgroundColor3 = palette.solid:Lerp(palette.wing, share)
back.BackgroundTransparency = 0.12 * (1 - share)
image.ImageColor3 = palette.ink
else
back.BackgroundColor3 = palette.ink:Lerp(palette.wing, share)
back.BackgroundTransparency = 1 - (rest + (Tokens.alpha.ghostHover - rest) * share)
image.ImageColor3 = palette.dim:Lerp(palette.ink, share)
end
if edge then
edge.Color = palette.ink
edge.Transparency = if isFrosted then 0.84 - 0.2 * share else 1
end
end)
Press.driven(scope, button, back, function(sunk)
image.ImageTransparency = Press.fade(0, sunk)
end)
button.Activated:Connect(onClick)
return button
end
function Circle.new(scope, parent, icon, onClick, props)
return build(scope, parent, icon, onClick, props, SIZE, ICON, Tokens.alpha.ghost, Tokens.radius.small)
end
function Circle.flat(scope, parent, icon, onClick, props)
return build(scope, parent, icon, onClick, props, FLAT_SIZE, FLAT_ICON, 0, Tokens.radius.normal)
end
Circle.flatSize = FLAT_SIZE
return table.freeze(Circle)
end
modules["frontend/color"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Mixer = import("frontend/mixer")
local Paint = import("frontend/paint")
local Row = import("frontend/row")
local Toggle = import("frontend/toggle")
local View = import("frontend/view")
local WIDTH = 30
local HEIGHT = 20
local Color = {}
function Color.render(mount, control)
local view, flags, flag = mount.view, mount.services.flags, control.flag 
local row = Row.new(mount, control)
local function read()
local value = Flags.get(flags, flag)
return if typeof(value) == "Color3" then value else control.default
end
local swatch = Gui.button(row.slot, { Size = UDim2.fromOffset(WIDTH, HEIGHT), BackgroundTransparency = 0, LayoutOrder = 4 })
Gui.corner(swatch, Tokens.radius.small)
local edge = Paint.edge(view.scope, swatch, "ink", Tokens.alpha.checkEdge)
Hover.driven(view.scope, swatch, function(share, _palette)
edge.Transparency = 1 - Tokens.alpha.checkEdge - (Tokens.alpha.checkEdgeHover - Tokens.alpha.checkEdge) * share
end)
View.watch(view, function()
swatch.BackgroundColor3 = read()
end)
local function open()
Mixer.open(mount.host, swatch, row.root, read(), function(value)
Flags.set(flags, flag, value)
View.refresh(view)
end)
end
swatch.Activated:Connect(open)
row.root.Activated:Connect(open)
if control.toggle then
Toggle.box(mount, control.toggle, nil, row.slot, 5)
end
return row.root
end
return table.freeze(Color)
end
modules["frontend/columns"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Columns = {}
function Columns.fit(width, least, most, gap)
return math.clamp(math.floor((width + gap) / (least + gap)), 1, math.max(most, 1))
end
function Columns.watch(scope, item, apply)
local last = 0
local function check()
local width = math.floor(item.AbsoluteSize.X / Gui.scaleOf(item))
if width > 0 and width ~= last then
last = width
apply(width)
end
end
Cleaner.add(scope, item:GetPropertyChangedSignal("AbsoluteSize"):Connect(check))
check()
end
function Columns.new(parent, count, gap, rowGap)
Gui.make("UIListLayout", {
FillDirection = Enum.FillDirection.Horizontal,
Padding = UDim.new(0, gap),
SortOrder = Enum.SortOrder.LayoutOrder,
}, parent)
local columns = {}
local inset = math.ceil(gap * (count - 1) / count)
for i = 1, count do
local column = Gui.stack(parent, rowGap or gap, { Size = UDim2.new(1 / count, -inset, 0, 0), LayoutOrder = i })
table.insert(columns, column)
end
return columns
end
function Columns.grid(parent, count, gap, height)
local inset = math.ceil(gap * (count - 1) / count) + 1
return Gui.make("UIGridLayout", {
CellPadding = UDim2.fromOffset(gap, gap),
CellSize = UDim2.new(1 / count, -inset, 0, height),
SortOrder = Enum.SortOrder.LayoutOrder,
}, parent)
end
function Columns.flow(scope, parent, most, least, gap, items, weights, width)
local columns = Columns.new(parent, most, gap)
local current = 0
local function arrange(wide)
local count = Columns.fit(wide, least, most, gap)
if count == current then
return
end
current = count
local loads = table.create(count, 0)
local inset = math.ceil(gap * (count - 1) / count)
for i, column in columns do
column.Visible = i <= count
column.Size = UDim2.new(1 / count, -inset, 0, 0)
end
for i, item in items do
local at = (i - 1) % count + 1
if weights then
for other, load in loads do
if load < loads[at] then
at = other
end
end
loads[at] += weights[i]
end
item.LayoutOrder = i
item.Parent = columns[at]
end
end
arrange(width)
Columns.watch(scope, parent, arrange)
end
function Columns.follow(scope, holder, layout, least, most, gap, height)
Columns.watch(scope, holder, function(width)
local count = Columns.fit(width, least, most, gap)
local cellWidth = math.max(1, math.floor((width - gap * (count - 1)) / count))
layout.CellSize = UDim2.fromOffset(cellWidth, height)
end)
end
return table.freeze(Columns)
end
modules["frontend/controls"] = function(...)
local import = ...
local Advanced = import("frontend/advanced")
local Button = import("frontend/button")
local Cards = import("frontend/cards")
local Chips = import("frontend/chips")
local Choice = import("frontend/choice")
local ColorRow = import("frontend/color")
local Corner = import("frontend/corner")
local Grid = import("frontend/grid")
local Hero = import("frontend/hero")
local Input = import("frontend/input")
local Kit = import("frontend/kit")
local Label = import("frontend/label")
local List = import("frontend/list")
local Matrix = import("frontend/matrix")
local Pair = import("frontend/pair")
local Palette = import("frontend/palette")
local Presets = import("frontend/presets")
local Slider = import("frontend/slider")
local Toggle = import("frontend/toggle")
local View = import("frontend/view")

local RENDERERS = {
advanced = Advanced.render,
button = Button.render,
cards = Cards.render,
chips = Chips.render,
color = ColorRow.render,
corner = Corner.render,
custom = Kit.render,
dropdown = Choice.render,
grid = Grid.render,
hero = Hero.render,
input = Input.render,
label = Label.render,
list = List.render,
matrix = Matrix.render,
pair = Pair.render,
palette = Palette.render,
presets = Presets.render,
segment = Choice.render,
slider = Slider.render,
toggle = Toggle.render,
}
local Controls = {}
function Controls.render(mount, control)
local root = RENDERERS[control.kind](mount, control)
mount.view.roots[control] = root
local show = control.show
if show then
View.watch(mount.view, function()
root.Visible = show()
end)
end
return root
end
return table.freeze(Controls)
end
modules["frontend/corner"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Row = import("frontend/row")
local View = import("frontend/view")
local WIDTH, HEIGHT = 64, 42
local BAR_WIDTH, BAR_HEIGHT = 20, 8
local INSET = 5
local BAR_RADIUS = 3
local GLIDE = 0.45
local SPOTS = {
{ value = "TopLeft", at = Vector2.new(0, 0) },
{ value = "TopRight", at = Vector2.new(1, 0) },
{ value = "BottomLeft", at = Vector2.new(0, 1) },
{ value = "BottomRight", at = Vector2.new(1, 1) },
}
local Corner = {}
local function place(item, at)
item.AnchorPoint = at
item.Position = UDim2.new(at.X, INSET * (1 - 2 * at.X), at.Y, INSET * (1 - 2 * at.Y))
end
function Corner.render(mount, control)
local view, flags, flag = mount.view, mount.services.flags, control.flag 
local scope = view.scope
local row = Row.new(mount, control)
local screen = Gui.frame(row.slot, { Size = UDim2.fromOffset(WIDTH, HEIGHT), LayoutOrder = 4 })
Paint.fill(scope, screen, "ink", Tokens.alpha.field)
Gui.corner(screen, Tokens.radius.normal)
Paint.edge(scope, screen, "ink")
local marker = Gui.frame(screen, { Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT), ZIndex = 2 })
Paint.fill(scope, marker, "pink")
Gui.corner(marker, BAR_RADIUS)
local aim = Vector2.zero
local from = Vector2.zero
local travel = Motion.value(scope, 1, function(share)
place(marker, from:Lerp(aim, share))
end)
local isPlaced = false
for _, spot in SPOTS do
local at = spot.at
local button = Gui.button(screen, { Name = spot.value, AnchorPoint = at, Position = UDim2.fromScale(at.X, at.Y), Size = UDim2.fromScale(0.5, 0.5), ZIndex = 3 })
local ghost = Gui.frame(screen, { Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT) })
place(ghost, at)
Gui.corner(ghost, BAR_RADIUS)
Hover.driven(scope, button, function(share, palette)
ghost.BackgroundColor3 = palette.ink
ghost.BackgroundTransparency = 1 - (Tokens.alpha.line + (Tokens.alpha.track - Tokens.alpha.line) * share)
end)
View.watch(view, function()
if Flags.get(flags, flag) ~= spot.value then
return
end
if not isPlaced then
isPlaced = true
from, aim = at, at
place(marker, at)
elseif aim ~= at then
from, aim = from:Lerp(aim, travel.current), at
Motion.set(travel, 0)
Motion.to(travel, 1, GLIDE, "glide")
end
end)
button.Activated:Connect(function()
if Flags.get(flags, flag) == spot.value then
return
end
Flags.set(flags, flag, spot.value)
View.refresh(view)
local changed = control.onChange
if changed then
changed(spot.value)
end
end)
end
return row.root
end
return table.freeze(Corner)
end
modules["frontend/dialog"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Text = import("frontend/text")
local WIDTH = 350
local PAD = 18
local TITLE = 22
local BUTTON = 30
local LINE = 18
local BLANK = 8
local SPACE = 12
local BUTTON_GAP = 14
local PERFORMANCE_LINES = {
"If you continue, the menu switches to a low end",
"mode which has no animations and some",
"customization features removed to improve",
"performance, this is only recommended if you have",
"a low end device or low performance.",
}











local Dialog = {}
local function wrapLines(lines, maxWidth)
local out = {}
for _, raw in lines do
if raw == "" then
table.insert(out, "")
continue
end
if Text.width(raw, Tokens.text.body) <= maxWidth then
table.insert(out, raw)
continue
end
local current = ""
for word in string.gmatch(raw, "%S+") do
local candidate = if current == "" then word else `{current} {word}`
if current ~= "" and Text.width(candidate, Tokens.text.body) > maxWidth then
table.insert(out, current)
current = word
else
current = candidate
end
end
if current ~= "" then
table.insert(out, current)
end
end
return out
end
local function bodyHeight(wrapped)
local total = 0
for _, line in wrapped do
total += if line == "" then BLANK else LINE
end
return total
end
function Dialog.question(lines, onConfirm)
return { title = "Confirm", lines = lines, confirm = "Yes", cancel = "No", onConfirm = onConfirm }
end
function Dialog.performance(onConfirm)
return { title = "Warning", lines = PERFORMANCE_LINES, confirm = "Confirm", cancel = "Cancel", isLocked = true, width = 400, onConfirm = onConfirm }
end
function Dialog.popup(dialog)
local width = dialog.width or WIDTH
local wrapped = wrapLines(dialog.lines, width - PAD * 2)
return {
width = width,
height = PAD * 2 + TITLE + SPACE + bodyHeight(wrapped) + BUTTON_GAP + BUTTON,
isLocked = dialog.isLocked,
isOver = true,
build = function(scope, parent, _size, close)
Gui.padding(parent, PAD)
Text.new(scope, parent, dialog.title, Tokens.text.sheetTitle, "ink")
local y = TITLE + SPACE
for _, line in wrapped do
if line == "" then
y += BLANK
else
Text.new(scope, parent, line, Tokens.text.body, "dim", { Position = UDim2.fromOffset(0, y) })
y += LINE
end
end
local buttons = Gui.frame(parent, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, BUTTON) })
Gui.row(buttons, Tokens.space.snug, Enum.HorizontalAlignment.Right)
local cancel = dialog.cancel
if cancel then
Action.new(scope, buttons, { label = cancel, height = BUTTON, order = 1 }).root.Activated:Connect(function()
close()
if dialog.onCancel then
task.spawn(dialog.onCancel)
end
end)
end
local confirm = Action.new(scope, buttons, { label = dialog.confirm, height = BUTTON, order = 2, isPrimary = true })
local left = dialog.wait or 0
local function relabel()
confirm.setDisabled(left > 0)
confirm.setLabel(if left > 0 then `{dialog.confirm} in {left}s` else dialog.confirm)
end
relabel()
task.spawn(function()
while left > 0 do
task.wait(1)
if scope.closed then
return
end
left -= 1
relabel()
end
end)
confirm.root.Activated:Connect(function()
if left > 0 then
return
end
close()
if dialog.onConfirm then
task.spawn(dialog.onConfirm)
end
end)
end,
}
end
return table.freeze(Dialog)
end
modules["frontend/dropdown"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Icons = import("frontend/icons")
local Text = import("frontend/text")
local View = import("frontend/view")
local Menu = import("frontend/dropdown/menu")
local WIDTH = 140
local SIDE = 10

local Dropdown = {}
function Dropdown.new(mount, parent, options)
local scope = mount.view.scope
local width = options.width or WIDTH
local button = Gui.button(parent, { Size = UDim2.fromOffset(width, Tokens.size.control), LayoutOrder = options.order or 0 })
Gui.corner(button, Tokens.radius.small)
local label = Text.new(scope, button, "", Tokens.text.button, "ink", {
AutomaticSize = Enum.AutomaticSize.None,
Position = UDim2.fromOffset(SIDE, 0),
Size = UDim2.new(1, -SIDE * 2 - Tokens.size.icon, 1, 0),
TextTruncate = Enum.TextTruncate.AtEnd,
})
local chevron = Icons.new(scope, button, "down", "faint", Tokens.size.icon - 2, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -SIDE + 2, 0.5, 0) })
Hover.driven(scope, button, function(share, palette)
button.BackgroundColor3 = palette.ink
local rest = if options.isFlat then 0 else Tokens.alpha.field
button.BackgroundTransparency = 1 - (rest + (Tokens.alpha.fieldHover - rest) * share)
chevron.ImageColor3 = palette.faint:Lerp(palette.ink, share)
end)
View.watch(mount.view, function()
local value = options.read()
if label.Text ~= value then
label.Text = value
end
end)
button.Activated:Connect(function()
Menu.open(mount.host, button, width, options)
end)
end
return table.freeze(Dropdown)
end
modules["frontend/dropdown/menu"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Scroll = import("frontend/scroll")
local Text = import("frontend/text")
local ITEM = 28
local SHOWN = 7
local PADDING = 4
local SIDE = 10

local Menu = {}
local function item(scope, parent, value, index, isChosen, slot)
local button = Gui.button(parent, { Size = UDim2.new(1, 0, 0, ITEM), LayoutOrder = index })
Gui.corner(button, Tokens.radius.small)
local label = Text.new(scope, button, value, Tokens.text.button, "ink", {
AutomaticSize = Enum.AutomaticSize.None,
Position = UDim2.fromOffset(SIDE, 0),
Size = UDim2.new(1, -SIDE * 2, 1, 0),
TextTruncate = Enum.TextTruncate.AtEnd,
})
Hover.driven(scope, button, function(share, palette)
button.BackgroundColor3 = if isChosen then palette.pink else palette.ink
button.BackgroundTransparency = 1 - ((if isChosen then Tokens.alpha.tagOn else 0) + Tokens.alpha.ghost * share)
label.TextColor3 = if isChosen then palette.ink else palette.list:Lerp(palette.ink, share)
end)
if slot then
local appear = Motion.value(scope, 0, function(share)
label.TextTransparency = 1 - share
label.Position = UDim2.fromOffset(SIDE - 6 * (1 - share), 0)
end)
Motion.to(appear, 1, Tokens.time.menu, "expoOut", slot * Tokens.time.menuStagger)
end
return button
end
function Menu.open(host, anchor, width, source)
local values = source.values()
local height = math.clamp(#values, 1, SHOWN) * ITEM + PADDING * 2
host.openFlyout({
anchor = anchor,
width = width,
height = height,
build = function(scope, parent, close)
local scroll = Scroll.new(scope, parent, { rank = Tokens.rank.menu, fade = "menu" })
local list = Gui.stack(scroll.frame)
Gui.padding(list, PADDING, if #values > SHOWN then Scroll.lane else PADDING)
local chosen = source.read()
local chosenIndex = table.find(values, chosen) or 1
local offsetRows = math.clamp(chosenIndex - math.ceil(SHOWN / 2), 0, math.max(#values - SHOWN, 0))
local first = offsetRows + 1
local last = math.min(#values, offsetRows + SHOWN)
for index, value in values do
local slot = if index >= first and index <= last then index - first else nil
local button = item(scope, list, value, index, value == chosen, slot)
button.Activated:Connect(function()
close()
if value ~= source.read() then
source.pick(value)
end
end)
end
scroll.scrollTo(offsetRows * ITEM * Gui.scaleOf(scroll.holder), true)
end,
})
end
return table.freeze(Menu)
end
modules["frontend/field"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local SIDE = 9
local SHAKE = 7
local SHAKE_TIME = 0.5









local Field = {}
function Field.new(scope, parent, options)
local root = Gui.frame(parent, { Size = UDim2.fromOffset(options.width, Tokens.size.control), LayoutOrder = options.order or 0 })
local face = Gui.frame(root, { Size = UDim2.fromScale(1, 1) })
Gui.corner(face, Tokens.radius.small)
local edge = Gui.stroke(face)
local box = Gui.make("TextBox", {
BackgroundTransparency = 1,
Position = UDim2.fromOffset(SIDE, 0),
Size = UDim2.new(1, -SIDE * 2, 1, 0),
ClearTextOnFocus = false,
ClipsDescendants = true,
Text = "",
PlaceholderText = options.placeholder or "",
TextXAlignment = if options.center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
}, face)
Text.apply(box, Tokens.text.button)
Paint.text(scope, box, "ink")
local hover = nil
local focus = nil
local function draw(_share, palette)
local over = if hover then hover.current else 0
local focused = if focus then focus.current else 0
face.BackgroundColor3 = palette.ink
face.BackgroundTransparency = 1 - (Tokens.alpha.field + (Tokens.alpha.fieldHover - Tokens.alpha.field) * over)
box.PlaceholderColor3 = palette.faint
edge.Color = palette.pink
edge.Transparency = 1 - focused
end
hover = Hover.driven(scope, face, draw)
focus = Paint.driven(scope, 0, draw)
local shake = Motion.value(scope, 1, function(share)
face.Position = UDim2.fromOffset(-SHAKE * math.cos(share * math.pi * 5) * (1 - share), 0)
end)
local committed = ""
box.Focused:Connect(function()
Motion.to(focus , 1, Tokens.time.fade, "css")
end)
box.FocusLost:Connect(function()
Motion.to(focus , 0, Tokens.time.fade, "css")
if box.Text == committed then
return
end
if options.onCommit(box.Text) then
committed = box.Text
else
box.Text = committed
Motion.set(shake, 0)
Motion.to(shake, 1, SHAKE_TIME, "linear")
end
end)
local maximum = options.maxLength
if maximum then
box:GetPropertyChangedSignal("Text"):Connect(function()
if #box.Text > maximum then
box.Text = string.sub(box.Text, 1, maximum)
end
end)
end
return {
root = root,
box = box,
show = function(value)
if value ~= committed and not box:IsFocused() then
committed = value
box.Text = value
end
end,
}
end
return table.freeze(Field)
end
modules["frontend/flyout"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Scroll = import("frontend/scroll")
local Soft = import("frontend/soft")
local GAP = 6
local EDGE = 8

local Flyouts = {}
function Flyouts.new(scope, layer)
local current = nil
local currentAnchor = nil
local currentUnclip = nil
local closing = nil
local function close()
local open = current
if not open then
return false
end
local unclip = currentUnclip
local anchor = currentAnchor
current = nil
currentAnchor = nil
currentUnclip = nil
if unclip and anchor then
closing = { scope = open, anchor = anchor, unclip = unclip }
Motion.to(unclip, 0, Tokens.time.menuOut, "expoIn", nil, function()
Cleaner.destroy(open)
end)
else
Cleaner.destroy(open)
end
return true
end
local function open(flyout)
local isSame = currentAnchor == flyout.anchor
close()
if isSame then
return
end
local last = closing
closing = nil
if last and last.anchor == flyout.anchor and not last.scope.closed and last.unclip.current > 0.001 then
current, currentAnchor, currentUnclip = last.scope, last.anchor, last.unclip
Motion.to(last.unclip, 1, Tokens.time.menu, "expoOut")
return
end
local own = Cleaner.new(scope)
current = own
currentAnchor = flyout.anchor
local scale = Gui.scaleOf(layer)
local corner = (flyout.anchor.AbsolutePosition - layer.AbsolutePosition) / scale
local anchor = flyout.anchor.AbsoluteSize / scale
local room = layer.AbsoluteSize / scale
local isAbove = corner.Y + anchor.Y + GAP + flyout.height > room.Y - EDGE and corner.Y - GAP - flyout.height > EDGE
local x = math.clamp(corner.X + anchor.X - flyout.width, EDGE, math.max(room.X - flyout.width - EDGE, EDGE))
local y = if isAbove then corner.Y - GAP else corner.Y + anchor.Y + GAP
local panel = Gui.button(layer, {
AnchorPoint = Vector2.new(0, if isAbove then 1 else 0),
Position = UDim2.fromOffset(x, y),
Size = UDim2.fromOffset(flyout.width, 0),
Selectable = false,
})
Cleaner.add(own, panel)
Soft.shadow(own, panel)
local face = Gui.frame(panel, { Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = 1 })
Paint.fill(own, face, "menu")
Gui.corner(face, Tokens.radius.normal)
Paint.edge(own, face, "ink", Tokens.alpha.lineStrong)
local content = Gui.frame(face, { Size = UDim2.fromOffset(flyout.width, flyout.height) })
local unclip = Motion.value(own, 0, function(share)
panel.Size = UDim2.fromOffset(flyout.width, flyout.height * share)
end)
currentUnclip = unclip
Motion.to(unclip, 1, Tokens.time.menu, "expoOut")
Scroll.block(own, panel, Tokens.rank.menu)
flyout.build(own, content, function()
close()
end)
task.defer(function()
if not own.closed then
Pointer.onPressOutside(own, { panel, flyout.holder or flyout.anchor }, close )
end
end)
Cleaner.add(own, flyout.anchor.Destroying:Connect(close ))
end
return { open = open, close = close }
end
return table.freeze(Flyouts)
end
modules["frontend/fold"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Settings = import("backend/settings")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Icons = import("frontend/icons")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local View = import("frontend/view")
local HEIGHT = 30
local SIDE = 12
local OPEN = 0.45

local Fold = {}
function Fold.cardId(title)
return `card/{title}`
end
function Fold.advancedId(control)
local name = View.read(control.name)
local title = if name == "" then "Advanced" else name
local first = control.controls[1] 
return `advanced/{title}/{if first then View.read(first.name) else ""}`, title
end
function Fold.new(mount, parent, options)
local scope, settings = mount.view.scope, mount.services.settings
local holder = Gui.stack(parent, 0, { LayoutOrder = options.order })
if not options.isFlush then
Surface.line(scope, holder, 1)
end
local head = Gui.button(holder, { Size = UDim2.new(1, 0, 0, HEIGHT), LayoutOrder = 2 })
Gui.padding(head, 0, SIDE)
local title = Text.new(scope, head, options.title, Tokens.text.note, "dim", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
local note = Text.new(scope, head, options.note or `{options.count} options`, Tokens.text.note, "faint", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0) })
local chevron = Icons.new(scope, head, "down", "faint", 12, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
Hover.driven(scope, head, function(share, palette)
title.TextColor3 = palette.dim:Lerp(palette.ink, share)
note.TextColor3 = palette.faint:Lerp(palette.dim, share)
end)
local clip = Gui.frame(holder, { Size = UDim2.fromScale(1, 0), ClipsDescendants = true, LayoutOrder = 3, Visible = false })
local body = Gui.stack(clip, 0)
local isBuilt = false
local isOpen = settings.openCards[options.id] == true or options.isOpen
local function measure(share)
chevron.Rotation = 180 * share
clip.Visible = share > 0.001
local isFull = share >= 0.999
clip.AutomaticSize = if isFull then Enum.AutomaticSize.Y else Enum.AutomaticSize.None
clip.Size = UDim2.new(1, 0, 0, if isFull then 0 else body.AbsoluteSize.Y / Gui.scaleOf(body) * share)
end
local open = Motion.value(scope, 0, measure)
local function show(isInstant)
if isOpen and not isBuilt then
isBuilt = true
options.build(body)
end
if isInstant then
Motion.set(open, if isOpen then 1 else 0)
return
end
if clip.AutomaticSize ~= Enum.AutomaticSize.None then
clip.Size = UDim2.new(1, 0, 0, clip.AbsoluteSize.Y / Gui.scaleOf(clip))
clip.AutomaticSize = Enum.AutomaticSize.None
end
clip.Visible = true
task.defer(function()
Motion.to(open, if isOpen then 1 else 0, OPEN, "expoOut")
end)
end
head.Activated:Connect(function()
isOpen = not isOpen
Settings.setOpen(settings, options.id, isOpen)
show(false)
end)
show(true)
return holder
end
return table.freeze(Fold)
end
modules["frontend/footer"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Tokens = import("shared/tokens")
local Shown = import("frontend/shown")
local Text = import("frontend/text")
local HEIGHT = 30
local FADE = 0.3

local Footer = {}
Footer.height = HEIGHT
function Footer.new(scope, parent)
local label = Text.new(scope, parent, "", Tokens.text.note, "faint", {
Name = "Footer",
AnchorPoint = Vector2.new(0, 0.5),
TextTransparency = 1,
ZIndex = 2,
})
local presence = Motion.value(scope, 0, function(share)
label.TextTransparency = 1 - share
end)
local current = nil
local lastValue = ""
local lastVisible = false
local pollAt = 0
Shown.loop(scope, parent, function(now)
if now - pollAt < 0.1 then
return
end
pollAt = now
local view = current
local read = if view then view.footer else nil
local value = if read then read() else ""
if value ~= "" and value ~= lastValue then
lastValue = value
label.Text = value
end
local isVisible = value ~= ""
if isVisible ~= lastVisible then
lastVisible = isVisible
Motion.to(presence, if isVisible then 1 else 0, FADE, "ease")
end
end)
return {
place = function(x)
label.Position = UDim2.new(0, x, 1, -HEIGHT / 2)
end,
follow = function(view)
current = view
end,
}
end
return table.freeze(Footer)
end
modules["frontend/glass"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Shown = import("frontend/shown")
local Pieces = import("frontend/glass/pieces")
local REG = "_rt"
local STRENGTH = 0.25
local PULL = 4
local PULL_VEC = Vector2.new(PULL, PULL)
local PULL_2VEC = Vector2.new(PULL * 2, PULL * 2)
local FOCUS, REACH = 51.6, 50
local max, min = math.max, math.min
local function store()
local box = Env.globals[REG]
if type(box) ~= "table" then
box = {}
Env.globals[REG] = box
end
return box
end

local panes = {}
local Glass = {}
function Glass.add(scope, target, radius)
local pane = { target = target, radius = radius, pieces = nil }
table.insert(panes, pane)
Cleaner.add(scope, function()
local at = table.find(panes, pane)
if at then
table.remove(panes, at)
end
local made = pane.pieces
if made then
made.destroy()
pane.pieces = nil
end
end)
end
function Glass.start(scope, settings)
local lighting = Env.service("Lighting")
local workspaceService = Env.service("Workspace")
local runService = Env.service("RunService")
local guiService = Env.service("GuiService")
local http = (Env.service("HttpService")) 
local box = store()
if typeof(box.g) == "Instance" then
pcall(box.g.Destroy, box.g)
box.g = nil
end
local tag = http:GenerateGUID(false)
local effect = nil
local hasVisible = false
local function focus(isWanted)
if isWanted and not effect then
local created = Gui.make("DepthOfFieldEffect", { Name = tag, FarIntensity = 0, NearIntensity = STRENGTH, FocusDistance = FOCUS, InFocusRadius = REACH }, lighting)
effect = created
box.g = created
elseif not isWanted and effect then
if box.g == effect then
box.g = nil
end
effect:Destroy()
effect = nil
end
end
local function draw()
local isGlass = Theme.current().isGlass and not settings.values.lowEnd
if not isGlass then
if hasVisible or effect then
for _, pane in panes do
if pane.pieces then
pane.pieces.hide()
end
end
hasVisible = false
focus(false)
end
return
end
local camera = workspaceService.CurrentCamera
if not camera then
if hasVisible or effect then
for _, pane in panes do
if pane.pieces then
pane.pieces.hide()
end
end
hasVisible = false
focus(false)
end
return
end
local count = 0
local inset = guiService:GetGuiInset()
for _, pane in panes do
local target = pane.target
local size = target.AbsoluteSize
if Shown.is(target) and size.X > PULL * 4 and size.Y > PULL * 4 then
local made = pane.pieces or Pieces.new(tag)
pane.pieces = made
local radius = max(pane.radius * Gui.scaleOf(target) - PULL / 2, PULL)
local corner = target.AbsolutePosition + inset + PULL_VEC
made.place(camera , corner, size - PULL_2VEC, min(radius, size.Y / 2 - PULL))
count += 1
elseif pane.pieces then
pane.pieces.hide()
end
end
hasVisible = count > 0
focus(hasVisible)
end
runService:BindToRenderStep(tag, Enum.RenderPriority.Camera.Value + 1, draw)
Cleaner.add(scope, function()
runService:UnbindFromRenderStep(tag)
focus(false)
end)
end
return table.freeze(Glass)
end
modules["frontend/glass/pieces"] = function(...)
local import = ...
local Gui = import("shared/gui")
local DEPTH = 0.2
local DEPTH_BEHIND = DEPTH * 1.002
local THIN = 0.001
local INV_THIN = 1 / THIN
local CLARITY = 0.98
local DISC_ROT = CFrame.Angles(0, math.pi / 2, 0)






local Pieces = {}
local function make(name, shape)
local part = Gui.make("Part", {
Name = name,
Material = Enum.Material.Glass,
Transparency = CLARITY,
Color = Color3.new(1, 1, 1),
Anchored = true,
CanCollide = false,
CanTouch = false,
CanQuery = false,
CastShadow = false,
Locked = true,
Size = Vector3.one * THIN,
})
return { part = part, mesh = Gui.make("SpecialMesh", { MeshType = shape }, part) }
end
local function at(camera, camPos, look, x, y, depth)
local ray = camera:ViewportPointToRay(x, y)
return ray.Origin + ray.Direction * ((depth - (ray.Origin - camPos):Dot(look)) / ray.Direction:Dot(look))
end
local function box(camera, camRot, camPos, look, piece, x0, y0, x1, y1)
local topLeft = at(camera, camPos, look, x0, y0, DEPTH)
local topRight = at(camera, camPos, look, x1, y0, DEPTH)
local bottomLeft = at(camera, camPos, look, x0, y1, DEPTH)
piece.mesh.Scale = Vector3.new((topRight - topLeft).Magnitude * INV_THIN, (bottomLeft - topLeft).Magnitude * INV_THIN, 1)
piece.part.CFrame = camRot + (topRight + bottomLeft) * 0.5
piece.part.Parent = camera
end
local function disc(camera, camRot, camPos, look, piece, x, y, radius)
local centre = at(camera, camPos, look, x, y, DEPTH_BEHIND)
local wide = (at(camera, camPos, look, x + radius, y, DEPTH_BEHIND) - centre).Magnitude * (2 * INV_THIN)
piece.mesh.Scale = Vector3.new(1, wide, wide)
piece.part.CFrame = (camRot + centre) * DISC_ROT
piece.part.Parent = camera
end
function Pieces.new(name)
local boxes = { make(name, Enum.MeshType.Brick), make(name, Enum.MeshType.Brick), make(name, Enum.MeshType.Brick) }
local discs = { make(name, Enum.MeshType.Cylinder), make(name, Enum.MeshType.Cylinder), make(name, Enum.MeshType.Cylinder), make(name, Enum.MeshType.Cylinder) }
local function each(run)
for _, piece in boxes do
run(piece)
end
for _, piece in discs do
run(piece)
end
end
return {
place = function(camera, corner, size, radius)
local camCF = camera.CFrame
local camRot, camPos, look = camCF.Rotation, camCF.Position, camCF.LookVector
local x0, y0 = corner.X, corner.Y
local x1, y1 = x0 + size.X, y0 + size.Y
box(camera, camRot, camPos, look, boxes[1], x0 + radius, y0, x1 - radius, y1)
box(camera, camRot, camPos, look, boxes[2], x0, y0 + radius, x0 + radius, y1 - radius)
box(camera, camRot, camPos, look, boxes[3], x1 - radius, y0 + radius, x1, y1 - radius)
disc(camera, camRot, camPos, look, discs[1], x0 + radius, y0 + radius, radius)
disc(camera, camRot, camPos, look, discs[2], x1 - radius, y0 + radius, radius)
disc(camera, camRot, camPos, look, discs[3], x0 + radius, y1 - radius, radius)
disc(camera, camRot, camPos, look, discs[4], x1 - radius, y1 - radius, radius)
end,
hide = function()
each(function(piece)
piece.part.Parent = nil
end)
end,
destroy = function()
each(function(piece)
piece.part:Destroy()
end)
end,
}
end
return table.freeze(Pieces)
end
modules["frontend/grid"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Schema = import("backend/schema")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Columns = import("frontend/columns")
local Keybind = import("frontend/keybind")
local Gate = import("frontend/row/gate")
local Tile = import("frontend/tile")
local View = import("frontend/view")
local COLUMNS = 3
local HEIGHT = 56
local LEAST = 150
local Grid = {}
local function item(mount, parent, entry, order)
local services = mount.services
local bind = if entry.bind then `bind:{entry.bind}` else nil
local onCap = if bind then function()
Keybind.capture(mount, bind)
end else nil
local tile = Tile.new(mount.view.scope, parent, { title = entry.name, text = entry.sub, cap = if bind then "" else nil, onCap = onCap, order = order })
local flag = entry.flag
View.watch(mount.view, function()
tile.setActive(flag ~= nil and Flags.get(services.flags, flag) == true)
if bind then
local capture = services.binds.capture
local capturing = capture ~= nil and capture.id == bind
tile.setCap(Keybind.text(mount, bind, "none"), capturing)
end
end)
local press = Schema.press(services.flags, entry)
tile.root.Activated:Connect(function()
task.spawn(press)
View.refresh(mount.view)
end)
if bind then
tile.root.MouseButton2Click:Connect(function()
Keybind.capture(mount, bind)
end)
end
end
function Grid.render(mount, control)
local root = Gui.frame(mount.parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = mount.order })
local holder = Gui.frame(root, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
local most, height = control.columns or COLUMNS, control.tileHeight or HEIGHT
local layout = Columns.grid(holder, Columns.fit(mount.width, LEAST, most, Tokens.space.gap), Tokens.space.gap, height)
Columns.follow(mount.view.scope, holder, layout, LEAST, most, Tokens.space.gap, height)
for i, entry in control.items do
item(mount, holder, entry, i)
end
Gate.apply(mount, root, control)
return root
end
return table.freeze(Grid)
end
modules["frontend/header"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Reveal = import("frontend/reveal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Bird = import("frontend/bird")
local Circle = import("frontend/circle")
local Paint = import("frontend/paint")
local Segment = import("frontend/segment")
local Text = import("frontend/text")
local TITLE_Y = 14
local TABS_Y = 46
local SHORT, TALL = 56, 84
local EDGE = 12
local LOGO = 22
local APPEAR = 0.35
local CORNER = Circle.margin + Circle.size / 2







local Header = {}
function Header.new(scope, parent, services, handlers)
local options = services.options
local root = Gui.frame(parent, { Name = "Header", Size = UDim2.new(1, 0, 0, TALL), ZIndex = 2 })
local left = Gui.frame(root, { Size = UDim2.fromScale(1, 1) })
local indent = 0
if options.noSidebar then
Bird.new(scope, left, LOGO, { Position = UDim2.fromOffset(EDGE, TITLE_Y) }).play()
indent = LOGO + Tokens.space.gap
end
local top = Gui.frame(left, { Position = UDim2.fromOffset(EDGE + indent, TITLE_Y), Size = UDim2.fromOffset(0, 28) })
Gui.row(top, Tokens.space.gap)
local title = Text.new(scope, top, "", Tokens.text.title, "ink", { LayoutOrder = 1 })
local pill = Gui.frame(top, { AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2, Visible = false })
Paint.fill(scope, pill, "pink", Tokens.alpha.tagOn)
Gui.corner(pill, Tokens.radius.small)
Gui.padding(pill, 3, 8)
local pillText = Text.new(scope, pill, "", Tokens.text.tag, "pink")
local status = Text.new(scope, top, "", Tokens.text.note, "faint", { LayoutOrder = 3, Visible = false })
Circle.new(scope, root, "close", handlers.close, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -CORNER, 0, CORNER) })
Circle.new(scope, root, "minus", handlers.minimize, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -(CORNER + Circle.size + Tokens.space.gap), 0, CORNER) })
local pageNames = {}
local pageTabs = nil
if options.topNav then
local labels = {}
for _, page in services.schema.pages do
table.insert(labels, page.label)
table.insert(pageNames, page.name)
end
if #labels > 1 then
pageTabs = Segment.new(scope, left, {
labels = labels,
onPick = function(index)
handlers.page(pageNames[index])
end,
})
end
end
local sectionScope = Cleaner.new(scope)
local sectionKey = ""
local tabs = nil
local running = Cleaner.new(scope)
local function watchStatus(isShown)
Cleaner.destroy(running)
local read = options.status
if not isShown or not read then
return
end
running = Cleaner.new(scope)
Motion.loop(running, function(_now)
local value = read()
status.Visible = value ~= nil and value ~= ""
if value and status.Text ~= value then
status.Text = value
end
end)
end
return {
root = root,
setLeft = function(x)
left.Position = UDim2.fromOffset(x, 0)
left.Size = UDim2.new(1, -x, 1, 0)
end,
setShown = watchStatus,
show = function(name, sections, index, page, tag)
title.Text = name
local hasTag = tag ~= nil and tag ~= ""
pill.Visible = hasTag
if hasTag then
pillText.Text = tag 
end
local height = SHORT
if pageTabs then
pageTabs.root.Position = UDim2.fromOffset(EDGE, TABS_Y)
pageTabs.select(table.find(pageNames, page) or 0)
height = TALL
end
local key = `{page}/{table.concat(sections, "/")}`
if key ~= sectionKey then
sectionKey = key
Cleaner.destroy(sectionScope)
sectionScope = Cleaner.new(scope)
tabs = nil
if #sections > 1 then
local made = Segment.new(sectionScope, left, { labels = sections, onPick = handlers.section })
local holder = Gui.frame(left, { Position = UDim2.fromOffset(EDGE, height - SHORT + TABS_Y), Size = made.root.Size })
made.root.Parent = holder
Cleaner.add(sectionScope, holder)
Motion.to(Reveal.tween(sectionScope, holder, made.root, 1, 0), 1, APPEAR, "ease")
tabs = made
end
end
if tabs then
tabs.select(index)
height += TALL - SHORT
end
root.Size = UDim2.new(1, 0, 0, height)
return height
end,
}
end
return table.freeze(Header)
end
modules["frontend/hero"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Surface = import("frontend/surface")
local Swap = import("frontend/swap")
local Text = import("frontend/text")
local View = import("frontend/view")
local PADDING = 14
local Hero = {}
function Hero.render(mount, control)
local view, scope = mount.view, mount.view.scope
local content = View.block(view, mount.parent, mount.order)
local card = Surface.card(scope, content)
Gui.padding(card.frame, PADDING)
Gui.column(card.frame, 2, Enum.HorizontalAlignment.Center)
local figure = Text.new(scope, card.frame, control.read(), Tokens.text.hero, "ink", { LayoutOrder = 1 })
local show = Swap.new(scope, figure)
local caption = Text.new(scope, card.frame, "", Tokens.text.note, "faint", { LayoutOrder = 2 })
View.text(view, caption, control.name or control.text)
View.watch(view, function()
caption.Visible = caption.Text ~= ""
show(control.read())
end)
return content.Parent 
end
return table.freeze(Hero)
end
modules["frontend/home/cards"] = function(...)
local import = ...
local Account = import("backend/account")
local Live = import("backend/live")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Hover = import("frontend/hover")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local View = import("frontend/view")
local Format = import("frontend/home/format")
local TOP = 13
local SIDE = 16
local BOTTOM = 14
local HEAD = 28
local ROW = 19
local ROW_GAP = 3
local RETRY = 26
local Cards = {}
local function watch(mount, label, read)
View.watch(mount.view, function()
local text = read()
if label.Text ~= text then
label.Text = text
end
end)
end
local function base(mount, parent, title, order, read)
local scope = mount.view.scope
local card = Surface.card(scope, parent, { Size = UDim2.fromScale(1, 1), AutomaticSize = Enum.AutomaticSize.None, LayoutOrder = order })
Hover.outline(scope, card.frame, card.stroke)
Gui.padding(card.frame, TOP, SIDE, BOTTOM, SIDE)
local head = Gui.frame(card.frame, { Size = UDim2.new(1, 0, 0, HEAD) })
Text.new(scope, head, title, Tokens.text.stat, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
local figure = Text.new(scope, head, "", Tokens.text.statFigure, "ink", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
watch(mount, figure, read)
return Gui.stack(card.frame, ROW_GAP, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) })
end
local function line(mount, parent, name, order, read)
local scope = mount.view.scope
local row = Gui.frame(parent, { Size = UDim2.new(1, 0, 0, ROW), LayoutOrder = order })
Text.new(scope, row, name, Tokens.text.caption, "faint", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
local value = Text.new(scope, row, "", Tokens.text.caption, "dim", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
watch(mount, value, read)
return row
end
function Cards.key(mount, parent, order)
local view, scope, account = mount.view, mount.view.scope, mount.services.account
local body = base(mount, parent, "Key", order, function()
local big = Format.key(account.info)
return big
end)
local plan = line(mount, body, "Plan", 1, function()
local _, name = Format.key(account.info)
return name
end)
local ends = line(mount, body, "Ends", 2, function()
local _, _, date = Format.key(account.info)
return date or "-"
end)
local note = Text.paragraph(scope, body, "", Tokens.text.caption, "faint", { LayoutOrder = 3 })
local retry = Action.new(scope, body, { label = "Try again", order = 4, height = RETRY, isPrimary = true })
View.watch(view, function()
local _, small, date = Format.key(account.info)
note.Text = small
note.Visible = date == nil
plan.Visible = date ~= nil
ends.Visible = date ~= nil
retry.root.Visible = account.info.state == "offline"
end)
retry.root.Activated:Connect(function()
Account.load(account)
end)
end
function Cards.session(mount, parent, order)
local body = base(mount, parent, "Session", order, function()
return Format.clock(Live.session())
end)
line(mount, body, "Players", 1, Live.players)
line(mount, body, "Ping", 2, function()
return `{Live.ping()} ms`
end)
end
function Cards.features(mount, parent, order)
local services = mount.services
local body = base(mount, parent, "Features", order, function()
local on, total = Live.features(services.schema, services.flags)
return `{on} / {total}`
end)
line(mount, body, "Config", 1, function()
return services.settings.values.selectedConfig
end)
line(mount, body, "Executor", 2, Live.executor)
end
return table.freeze(Cards)
end
modules["frontend/home/dock"] = function(...)
local import = ...
local Motion = import("backend/motion")
local FADE_OUT = 0.15
local HEAD_OUT_DELAY = 0.025
local DOCK_OUT = 0.54
local DOCK_OUT_DELAY = 0.06
local DOCK_IN = 0.56
local HEAD_IN = 0.62
local HEAD_IN_DELAY = 0.08
local EXTRA_IN = 0.64
local EXTRA_IN_DELAY = 0.18
local FOCUS_SCALE = 0.985


local Dock = {}
function Dock.new(scope, slots, settle)
local phase = "Idle"
local above = 0
local height = Motion.value(scope, 1, function(value)
slots.applySlot(slots.top, above, math.clamp(value, 0, 1))
end)
local headVis = Motion.value(scope, 1, function(value)
local clamped = math.clamp(value, 0, 1)
slots.showHead(clamped, FOCUS_SCALE + (1 - FOCUS_SCALE) * clamped)
end)
local extraVis = if slots.showExtra
then Motion.value(scope, 1, function(value)
local clamped = math.clamp(value, 0, 1)
slots.lowerHolder.Visible = clamped > 0.001
(slots.showExtra )(clamped, FOCUS_SCALE + (1 - FOCUS_SCALE) * clamped)
end)
else nil
return {
phase = function()
return phase
end,
set = function(wanted)
local nextPhase = if wanted then "Entering" else "Leaving"
if (wanted and (phase == "Entering" or phase == "Searching")) or (not wanted and (phase == "Leaving" or phase == "Idle")) then
return
end
phase = nextPhase
if wanted then
if height.current >= 0.999 then
above = settle.measure()
end
Motion.to(headVis, 0, FADE_OUT, "ease", HEAD_OUT_DELAY)
if extraVis then
Motion.to(extraVis, 0, FADE_OUT, "ease")
end
Motion.to(height, 0, DOCK_OUT, "expoOut", DOCK_OUT_DELAY, function()
if phase == "Entering" then
phase = "Searching"
end
end)
else
above = math.max(above, settle.measure())
Motion.to(height, 1, DOCK_IN, "expoOut", nil, function()
if phase == "Leaving" then
phase = "Idle"
settle.sync()
end
end)
Motion.to(headVis, 1, HEAD_IN, "expoOut", HEAD_IN_DELAY)
if extraVis then
Motion.to(extraVis, 1, EXTRA_IN, "expoOut", EXTRA_IN_DELAY)
end
end
end,
}
end
return table.freeze(Dock)
end
modules["frontend/home/format"] = function(...)
local Format = {}
function Format.greeting()
local hour = tonumber(os.date("%H")) or 12
return if hour < 5 then "Good night" elseif hour < 12 then "Good morning" elseif hour < 18 then "Good afternoon" else "Good evening"
end
function Format.clock(seconds)
local whole = math.floor(seconds)
local hours, minutes, rest = whole // 3600, whole // 60 % 60, whole % 60
if hours > 0 then
return string.format("%d:%02d:%02d", hours, minutes, rest)
end
return string.format("%d:%02d", minutes, rest)
end
local function span(seconds)
local whole = math.max(0, math.floor(seconds))
local days, hours, minutes = whole // 86400, whole // 3600 % 24, whole // 60 % 60
if days > 0 then
return `{days}d {hours}h`
elseif hours > 0 then
return string.format("%dh %02dm", hours, minutes)
end
return string.format("%dm %02ds", minutes, whole % 60)
end
function Format.key(info)
if info.state == "none" then
return "No key", "This script is running without a key", nil
elseif info.state == "offline" then
return "Offline", "Could not reach oklo.lol, click to try again", nil
elseif info.state == "missing" then
return "Not found", "oklo.lol does not know this key", nil
elseif info.state == "loading" then
return "Checking", "Asking oklo.lol about your key", nil
end
local plan = info.plan or "Key"
local expires = info.expires
if info.isWaitingToStart and info.total then
local days = math.floor(info.total / 86400 + 0.5)
return `{days} {if days == 1 then "day" else "days"}`, plan, "Starts on first use"
elseif expires then
local left = expires - os.time()
return if left > 0 then span(left) else "Expired", plan, tostring(os.date("%d %b %Y", expires))
end
return "Lifetime", plan, "Never"
end
return table.freeze(Format)
end
modules["frontend/home/head"] = function(...)
local import = ...
local Live = import("backend/live")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Avatar = import("frontend/avatar")
local RoleTag = import("frontend/roletag")
local Text = import("frontend/text")
local View = import("frontend/view")
local Format = import("frontend/home/format")
local HEIGHT = 58
local AVATAR = 46
local DROP = 3
local GAP = 14
local WHO_GAP = 11
local STATES = { ready = "Key active", none = "No key", offline = "Offline", loading = "Checking", missing = "Key not found" }
local Head = {}
local function profile(mount, parent, order)
local scope, view, account = mount.view.scope, mount.view, mount.services.account
local holder = Gui.frame(parent, { Size = UDim2.fromOffset(0, AVATAR), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
Gui.row(holder, WHO_GAP)
Avatar.new(scope, holder, account, AVATAR, { LayoutOrder = 1 })
local words = Gui.frame(holder, { Size = UDim2.new(), AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2 })
Gui.column(words, 1)
local line = Gui.frame(words, { Size = UDim2.new(), AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 1 })
Gui.row(line, 4)
local name = Text.new(scope, line, "", Tokens.text.who, "ink", { LayoutOrder = 1 })
local handle = Text.new(scope, line, "", Tokens.text.who, "faint", { LayoutOrder = 2 })
local status = Text.new(scope, words, "", Tokens.text.caption, "faint", { LayoutOrder = 2 })
local tag = RoleTag.new(scope, holder, { LayoutOrder = 3 })
View.watch(view, function()
local info = account.info
local player = Live.player()
name.Text = info.name or player.DisplayName
handle.Text = `(@{info.username or player.Name})`
status.Text = STATES[info.state] or ""
tag.set(info.role)
end)
end
function Head.new(mount, parent)
local scope, view = mount.view.scope, mount.view
local row = Gui.frame(parent, { Size = UDim2.new(1, 0, 0, HEIGHT), LayoutOrder = 1 })
local words = Gui.frame(row, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(), AutomaticSize = Enum.AutomaticSize.XY })
Gui.column(words, 2)
Text.new(scope, words, "Home", Tokens.text.page, "ink", { LayoutOrder = 1 })
local greeting = Text.new(scope, words, "", Tokens.text.subtitle, "dim", { LayoutOrder = 2 })
local right = Gui.frame(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, DROP), Size = UDim2.new(), AutomaticSize = Enum.AutomaticSize.XY })
Gui.row(right, GAP)
profile(mount, right, 1)
View.watch(view, function()
local info = mount.services.account.info
local text = `{Format.greeting()}, {info.name or Live.player().DisplayName}`
if greeting.Text ~= text then
greeting.Text = text
end
end)
end
return table.freeze(Head)
end
modules["frontend/home"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Columns = import("frontend/columns")
local Search = import("frontend/search")
local Searchbox = import("frontend/searchbox")
local Sheet = import("frontend/sheet")
local Text = import("frontend/text")
local View = import("frontend/view")
local Cards = import("frontend/home/cards")
local Head = import("frontend/home/head")
local Stage = import("frontend/home/stage")
local WIDTH = 640
local TOP = 34
local DOCKED_TOP = 16
local MOST = math.huge
local GAP = 16
local CARD_HEIGHT = 112
local TILE_GAP = 12
local HEAD_GAP = 18
local LABEL_GAP = 10
local THREE_FROM = 540
local SETTLE = 0.1
local AWAY = 4000

local Home = {}
local function column(mount)
local holder = Gui.frame(mount.parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
Gui.padding(holder, DOCKED_TOP, 0, 0, 0)
local stack = Gui.stack(holder, 0, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
local layout = (stack:FindFirstChildOfClass("UIListLayout")) 
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
Gui.make("UISizeConstraint", { MaxSize = Vector2.new(WIDTH, math.huge) }, stack)
return View.within(mount, stack, nil, 0, math.min(WIDTH, mount.width)), stack
end
local function label(mount, parent, value, order)
return Text.new(mount.view.scope, parent, value, Tokens.text.section, "ink", { LayoutOrder = order, Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
end
local function summary(mount, parent)
local title = label(mount, parent, "Overview", 1)
local grid = Gui.frame(parent, { Size = UDim2.new(1, 0, 0, CARD_HEIGHT), LayoutOrder = 2 })
local layout = Columns.grid(grid, 3, TILE_GAP, CARD_HEIGHT)
Columns.watch(mount.view.scope, grid, function(width)
local count = if width >= THREE_FROM then 3 else 1
local rows = 3 / count
grid.Size = UDim2.new(1, 0, 0, CARD_HEIGHT * rows + TILE_GAP * (rows - 1))
layout.CellSize = UDim2.new(1 / count, -TILE_GAP * (count - 1) / count - 0.5, 0, CARD_HEIGHT)
end)
Cards.key(mount, grid, 1)
Cards.session(mount, grid, 2)
Cards.features(mount, grid, 3)
local cards = {}
for _, child in grid:GetChildren() do
if child:IsA("GuiObject") then
table.insert(cards, child)
end
end
table.sort(cards, function(first, second)
return first.LayoutOrder < second.LayoutOrder
end)
return cards, title
end
local function covering(area)
local layout = (area:FindFirstChildOfClass("UIListLayout")) 
local lift = Gui.padding(area, 0)
local isAway = false
return function(wanted)
if wanted == isAway then
return
end
isAway = wanted
if wanted then
lift.PaddingTop = UDim.new(0, -AWAY)
area.AutomaticSize = Enum.AutomaticSize.None
area.Size = UDim2.fromScale(1, 0)
return
end
lift.PaddingTop = UDim.new(0, 0)
area.Size = UDim2.new(1, 0, 0, math.floor(layout.AbsoluteContentSize.Y / Gui.scaleOf(area) + 0.5))
area.AutomaticSize = Enum.AutomaticSize.Y
task.delay(SETTLE, function()
if not isAway then
area.Size = UDim2.fromScale(1, 0)
end
end)
end
end
local function block(mount, order, gap)
local content = View.block(mount.view, mount.parent, order)
local list = (content:FindFirstChildOfClass("UIListLayout")) 
list.Padding = UDim.new(0, gap)
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
return content
end
function Home.build(mount, sections)
local scope = mount.view.scope
local inner, stack = column(mount)
local stage = Stage.new(scope, stack, mount.parent, {
top = TOP,
dockedTop = DOCKED_TOP,
most = MOST,
hasExtra = #sections > 0,
})
local headSlot = Gui.stack(stage.head, 0, { LayoutOrder = 1 })
Gui.padding(headSlot, 0, 0, HEAD_GAP, 0)
local headMount = View.within(inner, headSlot)
Head.new(headMount, block(headMount, 1, Tokens.space.snug))
local box = block(inner, 2, Tokens.space.snug)
local overviewSlot = Gui.stack(stage.overview, 0, { LayoutOrder = 1 })
Gui.padding(overviewSlot, GAP, 0, 0, 0)
local overviewMount = View.within(inner, overviewSlot)
local cards, title = summary(overviewMount, block(overviewMount, 1, LABEL_GAP))
local finder = Search.new(View.within(inner, Gui.stack(inner.parent, 0, { LayoutOrder = 4 })), {
area = stage.overview,
cards = cards,
title = title,
cover = covering(stage.overview),
})
for i, section in sections do
Sheet.rows(View.within(mount, View.block(mount.view, stage.extra, i)), section.rows)
end
local field = Searchbox.new(View.within(inner, box), {
order = 1,
onQuery = function(query, page)
local isSearching = string.match(query, "%S") ~= nil
stage.set(isSearching)
if isSearching then
finder.run(query, page)
else
finder.reset()
end
end,
})
return {
show = function(query, page)
field.set(query, page)
field.focus()
end,
focus = field.focus,
}
end
return table.freeze(Home)
end
modules["frontend/home/settle"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")


local Settle = {}
local function unitHeight(gui)
return math.floor(gui.AbsoluteSize.Y / Gui.scaleOf(gui) + 0.5)
end
function Settle.new(scope, stack, slots, bounds, isIdle)
local spaceH = 0
local restH = 0
local function computeSpace()
local viewport = stack:FindFirstAncestorOfClass("ScrollingFrame")
if not viewport or restH <= 0 then
return 0
end
local body = (viewport:FindFirstAncestor("Body")) 
local seen = viewport.AbsoluteSize.Y / Gui.scaleOf(viewport)
local above = if body then math.max(body.AbsoluteSize.Y / Gui.scaleOf(body) - seen, 0) else 0
local room = seen - above
return math.max(math.clamp(math.floor((room - restH) / 2), bounds.top, bounds.most) - bounds.dockedTop, 0)
end
local function applySpacer(height)
if math.abs(slots.spacer.Size.Y.Offset - height) > 1 then
slots.spacer.Size = UDim2.new(1, 0, 0, height)
slots.spacer.Visible = height > 0
end
end
local function sync()
if not isIdle() then
return
end
restH = stack.AbsoluteSize.Y / Gui.scaleOf(stack) - slots.spacer.Size.Y.Offset
spaceH = computeSpace()
applySpacer(spaceH)
end
local queue = Cleaner.queue(scope, sync)
local function measure()
if restH > 0 then
spaceH = computeSpace()
applySpacer(spaceH)
end
return spaceH + unitHeight(slots.head)
end
Cleaner.add(scope, stack:GetPropertyChangedSignal("AbsoluteSize"):Connect(queue))
task.defer(function()
local viewport = stack:FindFirstAncestorOfClass("ScrollingFrame")
if viewport and not scope.closed then
Cleaner.add(scope, viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(queue))
sync()
end
end)
return { measure = measure, sync = sync }
end
return table.freeze(Settle)
end
modules["frontend/home/slots"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Reveal = import("frontend/reveal")
local INTRO_ORDER = 1
local LOWER_ORDER = 3
local EXTRA_ORDER = 8











local Slots = {}
local function part(parent, order, scope)
local holder = Gui.frame(parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
local content = Gui.stack(holder, 0)
return content, Reveal.new(scope, holder, content)
end
function Slots.new(scope, stack, outside, hasExtra)
local top = Gui.stack(stack, 0, { LayoutOrder = INTRO_ORDER, ClipsDescendants = true })
local spacer = Gui.frame(top, { Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 1, Visible = false })
local head, showHead = part(top, 2, scope)
local overview = Gui.stack(stack, 0, { LayoutOrder = LOWER_ORDER })
local lowerHolder = Gui.frame(outside, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = EXTRA_ORDER, Visible = hasExtra })
local extra = Gui.stack(lowerHolder, 0)
local showExtra = if hasExtra then Reveal.new(scope, lowerHolder, extra) else nil
local function applySlot(slot, height, share)
if share >= 0.999 then
slot.Visible = true
slot.AutomaticSize = Enum.AutomaticSize.Y
slot.Size = UDim2.fromScale(1, 0)
elseif share <= 0.001 then
slot.Visible = false
else
slot.Visible = true
slot.AutomaticSize = Enum.AutomaticSize.None
slot.Size = UDim2.new(1, 0, 0, math.floor(height * share + 0.5))
end
end
return {
top = top,
spacer = spacer,
head = head,
overview = overview,
extra = extra,
lowerHolder = lowerHolder,
showHead = showHead,
showExtra = showExtra,
applySlot = applySlot,
}
end
return table.freeze(Slots)
end
modules["frontend/home/stage"] = function(...)
local import = ...
local Dock = import("frontend/home/dock")
local Settle = import("frontend/home/settle")
local Slots = import("frontend/home/slots")


local Stage = {}
function Stage.new(scope, stack, outside, options)
local slots = Slots.new(scope, stack, outside, options.hasExtra)
local dock = nil
local settle = Settle.new(scope, stack, slots, { top = options.top, dockedTop = options.dockedTop, most = options.most }, function()
return dock == nil or dock.phase() == "Idle"
end)
local controller = Dock.new(scope, slots, settle)
dock = controller
return {
head = slots.head,
overview = slots.overview,
extra = slots.extra,
set = controller.set,
}
end
return table.freeze(Stage)
end
modules["frontend/hover"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local userInput = (Env.service("UserInputService")) 
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Hover = {}
function Hover.watch(scope, target, changed)
if userInput.TouchEnabled and not userInput.MouseEnabled then
return
end
local isOver = false
local function set(over)
if over ~= isOver then
isOver = over
changed(over)
end
end
Cleaner.add(scope, target.MouseEnter:Connect(function()
set(true)
end))
Cleaner.add(scope, target.MouseLeave:Connect(function()
set(false)
end))
Cleaner.add(scope, target:GetPropertyChangedSignal("Visible"):Connect(function()
if not target.Visible then
set(false)
end
end))
end
function Hover.driven(scope, target, draw, duration)
local tween = Paint.driven(scope, 0, draw)
Hover.watch(scope, target, function(isOver)
Motion.to(tween, if isOver then 1 else 0, duration or Tokens.time.fade, "css")
end)
return tween
end
function Hover.outline(scope, target, stroke)
Hover.driven(scope, target, function(share, palette)
stroke.Color = palette.ink:Lerp(palette.pink, share)
stroke.Transparency = 1 - (Tokens.alpha.line + (Tokens.alpha.hoverOutline - Tokens.alpha.line) * share)
end)
end
return table.freeze(Hover)
end
modules["frontend/icons/atlasData"] = function(...)
return table.freeze({
file = { name = "icons-ff3d6c26.png", data = "" },
sizes = table.freeze({ 16, 18, 20, 24 }),
columns = table.freeze({
["home"] = 0,
["search"] = 24,
["target"] = 48,
["crosshair"] = 72,
["shield"] = 96,
["hand"] = 120,
["user"] = 144,
["eye"] = 168,
["help"] = 192,
["gear"] = 216,
["sliders"] = 240,
["file"] = 264,
["bell"] = 288,
["panel"] = 312,
["minus"] = 336,
["close"] = 360,
["down"] = 384,
["right"] = 408,
["check"] = 432,
["grid"] = 456,
["pin"] = 480,
["gamepad"] = 504,
["globe"] = 528,
["reset"] = 552,
["zap"] = 576,
["lock"] = 600,
["key"] = 624,
["keyboard"] = 648,
["save"] = 672,
["copy"] = 696,
["shield-check"] = 720,
["rocket"] = 744,
["users"] = 768,
["discord"] = 792,
["resize"] = 816,
["shirt"] = 840,
}),
rows = table.freeze({
[16] = 0,
[18] = 16,
[20] = 34,
[24] = 54,
}),
})
end
modules["frontend/icons"] = function(...)
local import = ...
local Assets = import("backend/assets")
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Data = import("frontend/icons/atlasData")
local SETTLED = 0.001
local SNAP = 1
local columns = Data.columns 
local sizes = Data.sizes 
local rows = Data.rows 
local Icons = {}
local function nearest(wanted)
local best = sizes[1]
for _, size in sizes do
if math.abs(size - wanted) < math.abs(best - wanted) then
best = size
end
end
return best
end
function Icons.new(scope, parent, name, tone, size, props)
local nominal = size or Tokens.size.icon
local image = Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = Assets.file(Data.file),
ResampleMode = Enum.ResamplerMode.Pixelated,
Size = UDim2.fromOffset(nominal, nominal),
})
Paint.image(scope, image, tone)
for key, value in props or {} do
(image )[key] = value
end
local isFitting = false
local function place(scale, isPassing)
local current = image.Size.X.Offset
local exact = nominal * scale
local pixels = nearest(math.floor(exact + 0.5))
local isSnapped = math.abs(pixels - exact) <= SNAP
local column = columns[name] or columns.grid or 0
local offset, area = Vector2.new(column, rows[pixels]), Vector2.new(pixels, pixels)
if image.ImageRectOffset ~= offset then
image.ImageRectOffset = offset
end
if image.ImageRectSize ~= area then
image.ImageRectSize = area
end
local mode = if isPassing or not isSnapped then Enum.ResamplerMode.Default else Enum.ResamplerMode.Pixelated
if image.ResampleMode ~= mode then
image.ResampleMode = mode
end
local wanted = if isSnapped then pixels / scale else nominal
if math.abs(wanted - current) > SETTLED then
isFitting = true
image.Size = UDim2.fromOffset(wanted, wanted)
isFitting = false
end
end
local function fit()
local current = image.Size.X.Offset
local shown = image.AbsoluteSize.X
if isFitting or current <= 0 or shown <= 0 then
return
end
local passing = Gui.passingOf(image)
place(Gui.scaleOf(image) / passing, math.abs(passing - 1) > SETTLED)
end
if image.Size.X.Offset > 0 then
local passing = if parent then Gui.passingOf(parent) else 1
place(if parent then Gui.scaleOf(parent) / passing else 1, math.abs(passing - 1) > SETTLED)
end
Cleaner.add(scope, image:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
image.Parent = parent
return image
end
return table.freeze(Icons)
end
modules["frontend/input"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Field = import("frontend/field")
local Row = import("frontend/row")
local View = import("frontend/view")
local SHARE = 0.34
local NARROWEST, WIDEST = 110, 180
local Input = {}
function Input.render(mount, control)
local view, flags, flag = mount.view, mount.services.flags, control.flag 
local row = Row.new(mount, control)
local field = Field.new(view.scope, row.slot, {
width = math.clamp(math.floor(mount.width * SHARE), NARROWEST, WIDEST),
placeholder = control.placeholder,
maxLength = control.maxLength,
order = 4,
onCommit = function(typed)
if control.numeric and typed ~= "" and not tonumber(typed) then
return false
end
Flags.set(flags, flag, typed)
return true
end,
})
View.watch(view, function()
field.show(tostring(Flags.get(flags, flag)))
end)
row.root.Activated:Connect(function()
field.box:CaptureFocus()
end)
return row.root
end
return table.freeze(Input)
end
modules["frontend/keybind"] = function(...)
local import = ...
local Binds = import("backend/binds")
local Keys = import("backend/keys")
local Settings = import("backend/settings")
local Action = import("frontend/action")
local View = import("frontend/view")
local WAITING = "Press a key"
local EMPTY = "Bind"
local HEIGHT = 22

local Keybind = {}
function Keybind.text(mount, id, empty)
local capture = mount.services.binds.capture
if capture and capture.id == id then
return "..."
end
local key = mount.services.settings.binds[id]
return if key and key ~= "" then Keys.short(key) else empty
end
function Keybind.capture(mount, id)
local services = mount.services
Binds.capture(services.binds, id, function(key)
if key then
Settings.setBind(services.settings, id, key)
end
end)
end
function Keybind.new(mount, parent, options)
local view, binds = mount.view, mount.services.binds
local chip = Action.new(view.scope, parent, { label = EMPTY, height = HEIGHT, order = options.order, width = options.width })
local function isCapturing()
local capture = binds.capture
return capture ~= nil and capture.id == options.id
end
View.watch(view, function()
local key = options.read()
chip.setLabel(if isCapturing() then WAITING elseif key == "" then EMPTY else Keys.short(key))
chip.setPrimary(isCapturing())
end)
chip.root.Activated:Connect(function()
Binds.capture(binds, options.id, function(key)
if key then
options.write(key)
end
end)
end)
end
function Keybind.option(mount, parent, id, order)
local settings = mount.services.settings
Keybind.new(mount, parent, {
id = id,
order = order,
read = function()
return settings.binds[id] or ""
end,
write = function(key)
Settings.setBind(settings, id, key)
end,
})
end
return table.freeze(Keybind)
end
modules["frontend/kit/basics"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local View = import("frontend/view")
local Handle = import("frontend/kit/handle")
local Basics = {}
function Basics.add(kit, mount, surface)
local view = mount.view
local scope = view.scope
function kit.text(value, x, y, options)
local chosen = options or {}
local style = { face = if chosen.bold then Tokens.text.card.face else Tokens.text.body.face, size = chosen.size or Tokens.text.body.size }
local label = Text.new(scope, surface, "", style, "ink", {
AnchorPoint = Vector2.new(if chosen.center then 0.5 else 0, 0.5),
Position = UDim2.fromOffset(x, y),
})
if chosen.color then
label.TextColor3 = chosen.color
end
View.text(view, label, value)
return Handle.new(label, label)
end
function kit.lines(values, y, step, size)
for i, value in values do
kit.text(value, 0, y + (i - 1) * step, { size = size })
end
end
function kit.rect(x, y, w, h, color, alpha, rounding)
local rect = Gui.frame(surface, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color, BackgroundTransparency = 1 - (alpha or 1) })
Gui.corner(rect, rounding or 0)
return Handle.new(rect)
end
function kit.line(x1, y1, x2, y2, color, thickness)
local from, to = Vector2.new(x1, y1), Vector2.new(x2, y2)
local along, middle = to - from, (from + to) / 2
local line = Gui.frame(surface, {
AnchorPoint = Vector2.new(0.5, 0.5),
Position = UDim2.fromOffset(middle.X, middle.Y),
Size = UDim2.fromOffset(along.Magnitude, thickness or 1),
Rotation = math.deg(math.atan2(along.Y, along.X)),
BackgroundColor3 = color,
BackgroundTransparency = 0,
})
return Handle.new(line)
end
function kit.image(url, x, y, w, h, rounding)
local image = Gui.make("ImageLabel", { BackgroundTransparency = 1, Image = url, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) }, surface)
Gui.corner(image, rounding or 0)
return Handle.new(image)
end
function kit.hit(x, y, w, h, onClick, onRightClick)
local button = Gui.button(surface, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), ZIndex = 4 })
Gui.corner(button, Tokens.radius.small)
Paint.fill(scope, button, "ink", 0)
button.Activated:Connect(onClick)
if onRightClick then
button.MouseButton2Click:Connect(onRightClick)
end
return Handle.new(button)
end
end
return table.freeze(Basics)
end
modules["frontend/kit/entry"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Text = import("frontend/text")
local SIDE = 10
local Entry = {}
function Entry.new(scope, parent, info)
local row = Gui.button(parent)
Gui.corner(row, Tokens.radius.small)
Gui.padding(row, 0, SIDE)
local words = Gui.frame(row, { Size = UDim2.fromScale(1, 1) })
Gui.column(words, 1).VerticalAlignment = Enum.VerticalAlignment.Center
Text.new(scope, words, info.title, Tokens.text.row, "ink", { LayoutOrder = 1 })
if info.sub then
Text.new(scope, words, info.sub, Tokens.text.small, "faint", { LayoutOrder = 2 })
end
local right = Gui.frame(row, { Size = UDim2.fromScale(1, 1) })
Gui.row(right, Tokens.space.snug, Enum.HorizontalAlignment.Right)
if info.badge then
local badge = Text.new(scope, right, info.badge, Tokens.text.tag, "pink", { LayoutOrder = 1 })
if info.badgeColor then
badge.TextColor3 = info.badgeColor
end
end
Hover.driven(scope, row, function(share, palette)
row.BackgroundColor3 = palette.ink
row.BackgroundTransparency = 1 - Tokens.alpha.ghost * share
end)
local click, alternate = info.onClick, info.onRightClick
if click then
row.Activated:Connect(click)
end
if alternate then
row.MouseButton2Click:Connect(alternate)
end
return row
end
return table.freeze(Entry)
end
modules["frontend/kit/handle"] = function(...)
local Handle = {}
function Handle.new(instance, label)
return {
instance = instance,
setText = function(value)
if label then
label.Text = value
end
end,
}
end
return table.freeze(Handle)
end
modules["frontend/kit"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Columns = import("frontend/columns")
local Text = import("frontend/text")
local View = import("frontend/view")
local Basics = import("frontend/kit/basics")
local Inputs = import("frontend/kit/inputs")
local Pages = import("frontend/kit/pages")
local Rows = import("frontend/kit/rows")
local SETTLE = 0.2
local Kit = {}
local function create(mount, surface, width, height, rebuild)
local kit = {
width = width,
height = height,
rebuild = rebuild,
measure = function(value, size)
return Text.width(value, { face = Tokens.text.body.face, size = size })
end,
onRefresh = function(refresh)
View.watch(mount.view, refresh)
end,
}
local function nested(parent, w, h)
return create(View.within(mount, parent), parent, w, h, rebuild)
end
Basics.add(kit, mount, surface)
Inputs.add(kit, mount, surface)
Rows.add(kit, mount, surface, nested)
Pages.add(kit, mount, surface, function(child, parent, w, h)
return create(child, parent, w, h, rebuild)
end)
return kit 
end
function Kit.build(mount, parent, width, height, build)
local scope = nil
local function rebuild(wide)
width = wide or width
if scope then
Cleaner.destroy(scope)
end
local fresh = Cleaner.new(mount.view.scope)
scope = fresh
local surface = Gui.frame(parent, { Size = UDim2.fromScale(1, 1) })
Cleaner.add(fresh, surface)
local child = View.within(mount, surface)
child.view = View.nested(mount.view, fresh)
build(create(child, surface, width, height, function()
task.defer(rebuild, nil)
end))
end
rebuild()
return rebuild
end
function Kit.render(mount, control)
local holder = Gui.frame(mount.parent, { Size = UDim2.new(1, 0, 0, control.height), LayoutOrder = mount.order, ClipsDescendants = true })
local rebuild = Kit.build(mount, holder, mount.width, control.height, control.build)
local built, ticket = mount.width, 0
Columns.watch(mount.view.scope, holder, function(width)
ticket += 1
local mine = ticket
task.delay(SETTLE, function()
if mine == ticket and not mount.view.scope.closed and math.abs(width - built) > 1 then
built = width
rebuild(width)
end
end)
end)
return holder
end
return table.freeze(Kit)
end
modules["frontend/kit/inputs"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Checkbox = import("frontend/checkbox")
local Field = import("frontend/field")
local Segment = import("frontend/segment")
local Text = import("frontend/text")
local View = import("frontend/view")
local Track = import("frontend/slider/track")
local Handle = import("frontend/kit/handle")
local LABEL = 16
local TRACK = 20
local Inputs = {}
function Inputs.add(kit, mount, surface)
local view = mount.view
local scope = view.scope
local function at(instance, x, y)
instance.Position = UDim2.fromOffset(x, y)
return Handle.new(instance)
end
function kit.button(x, y, w, h, label, onClick, options)
local chosen = options or {}
local disabled = chosen.disabled
local action = Action.new(scope, surface, {
label = "",
width = w,
height = h,
isPrimary = chosen.filled,
isDisabled = if disabled then disabled() else nil,
})
View.watch(view, function()
action.setLabel(View.read(label))
if disabled then
action.setDisabled(disabled())
end
local active = chosen.active
if active then
action.setPrimary(active())
end
end)
action.root.Activated:Connect(function()
if not disabled or not disabled() then
onClick()
end
end)
return at(action.root, x, y)
end
function kit.miniSwitch(x, y, read, write)
local box = Checkbox.new(scope, surface)
box.root.Activated:Connect(function()
write(not read())
View.refresh(view)
end)
View.watch(view, function()
box.set(read())
end)
return at(box.root, x, y)
end
function kit.switchRow(x, y, w, h, label, read, write)
local row = Gui.button(surface, { Size = UDim2.fromOffset(w, h) })
local name = Text.new(scope, row, label, Tokens.text.row, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
local box = Checkbox.new(scope, row)
box.root.AnchorPoint = Vector2.new(1, 0.5)
box.root.Position = UDim2.fromScale(1, 0.5)
local function flip()
write(not read())
View.refresh(view)
end
row.Activated:Connect(flip)
box.root.Activated:Connect(flip)
View.watch(view, function()
box.set(read())
end)
row.Position = UDim2.fromOffset(x, y)
return Handle.new(row, name)
end
function kit.slider(x, y, w, label, min, max, read, write, format)
local holder = Gui.frame(surface, { Size = UDim2.fromOffset(w, LABEL + TRACK) })
local name = Text.new(scope, holder, "", Tokens.text.note, "dim")
local function put(share)
write(min + (max - min) * math.clamp(share, 0, 1))
View.refresh(view)
end
local track = Track.new(scope, holder, {
width = w,
onShare = put,
onNudge = function(direction, share)
put(share + direction)
end,
})
track.root.Position = UDim2.fromOffset(0, LABEL)
View.watch(view, function()
local value = read()
name.Text = `{label}  {if format then format(value) else string.format("%.2f", value)}`
track.show(math.clamp((value - min) / math.max(max - min, 1e-6), 0, 1))
end)
return at(holder, x, y)
end
function kit.input(x, y, w, read, commit, numeric)
local field = Field.new(scope, surface, {
width = w,
onCommit = function(typed)
if numeric and not tonumber(typed) then
return false
end
commit(typed)
return true
end,
})
View.watch(view, function()
field.show(read())
end)
return at(field.root, x, y)
end
function kit.segment(x, y, w, labels, read, write)
local segment = Segment.new(scope, surface, {
labels = labels,
width = w,
onPick = function(index)
write(index)
View.refresh(view)
end,
})
View.watch(view, function()
segment.select(read())
end)
return at(segment.root, x, y)
end
end
return table.freeze(Inputs)
end
modules["frontend/kit/pages"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Reveal = import("frontend/reveal")
local View = import("frontend/view")
local ARRIVE_SCALE = 0.985
local FADE = 0.45
local RISE, RISE_TIME = 14, 0.55

local Pages = {}
function Pages.add(kit, mount, surface, create)
function kit.pages(x, y, w, h, first, draw)
local area = Gui.frame(surface, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) })
local scope = nil
local shown = 0
local function show(index, isAnimated)
if index == shown then
return
end
shown = index
if scope then
Cleaner.destroy(scope)
end
local fresh = Cleaner.new(mount.view.scope)
scope = fresh
local holder = Gui.frame(area, { Size = UDim2.fromScale(1, 1) })
Cleaner.add(fresh, holder)
local content = Gui.frame(holder, { Size = UDim2.fromScale(1, 1) })
local child = View.within(mount, content)
child.view = View.nested(mount.view, fresh)
draw(index, create(child, content, w, h))
if not isAnimated or Motion.isCalm() then
return
end
local fade = Reveal.tween(fresh, holder, content, ARRIVE_SCALE, 0)
local rise = Motion.value(fresh, 0, function(share)
holder.Position = UDim2.fromOffset(0, math.floor(RISE * (1 - share) + 0.5))
end)
Motion.set(fade, 0)
Motion.set(rise, 0)
Motion.to(fade, 1, FADE, "css")
Motion.to(rise, 1, RISE_TIME, "expoOut")
end
show(first, false)
return function(index)
show(index, true)
end
end
end
return table.freeze(Pages)
end
modules["frontend/kit/rows"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Scroll = import("frontend/scroll")
local Text = import("frontend/text")
local View = import("frontend/view")
local Handle = import("frontend/kit/handle")
local Entry = import("frontend/kit/entry")
local BUTTON = 28
local HEADER = 62

local Rows = {}
function Rows.add(kit, mount, surface, nest)
local view = mount.view
local scope = view.scope
local function button(x, y, w, label, onClick)
local action = Action.new(scope, surface, { label = label, width = w, height = BUTTON })
action.root.Position = UDim2.fromOffset(x, y)
action.root.Activated:Connect(onClick)
return action
end
function kit.listRow(x, y, w, h, info)
local row = Entry.new(scope, surface, info)
row.Position = UDim2.fromOffset(x, y)
row.Size = UDim2.fromOffset(w, h)
return Handle.new(row)
end
function kit.list(x, y, w, h, rowHeight, count, draw)
local scroll = Scroll.new(scope, surface, { rank = Tokens.rank.sheet, fade = if mount.surface == "sheet" then "bg" else nil, props = { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) } })
local content = Gui.stack(scroll.frame)
Gui.padding(content, 0, Scroll.lane)
local rows = nil
local shown = -1
local function refresh()
if rows then
Cleaner.destroy(rows)
end
local fresh = Cleaner.new(scope)
rows = fresh
shown = count()
for index = 1, shown do
local row = Gui.frame(content, { Size = UDim2.new(1, 0, 0, rowHeight), LayoutOrder = index })
Cleaner.add(fresh, row)
draw(index, nest(row, w - Scroll.lane * 2, rowHeight))
end
end
refresh()
View.watch(view, function()
if count() ~= shown then
refresh()
end
end)
return { refresh = refresh }
end
function kit.pager(x, y, w, read, maximum, write)
local function step(direction)
write(math.clamp(read() + direction, 1, math.max(maximum(), 1)))
View.refresh(view)
end
local back = button(x, y, BUTTON, "<", function()
step(-1)
end)
button(x + w - BUTTON, y, BUTTON, ">", function()
step(1)
end)
local label = Text.new(scope, surface, "", Tokens.text.note, "dim", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + BUTTON / 2) })
View.watch(view, function()
label.Text = `{read()} / {math.max(maximum(), 1)}`
end)
return Handle.new(back.root, label)
end
function kit.header(title, subtitle, onBack)
local left = Tokens.space.pad
if onBack then
button(left, Tokens.space.pad, BUTTON, "<", onBack)
left += BUTTON + Tokens.space.gap
end
kit.text(title, left, Tokens.space.pad + 9, { size = Tokens.text.sheetTitle.size, bold = true })
if subtitle then
Text.new(scope, surface, subtitle, Tokens.text.note, "faint", { Position = UDim2.fromOffset(left, Tokens.space.pad + 22) })
end
return HEADER
end
function kit.closeButton(label, onClick)
local action = button(Tokens.space.pad, kit.height - BUTTON - Tokens.space.pad, kit.width - Tokens.space.pad * 2, label, onClick)
return Handle.new(action.root)
end
end
return table.freeze(Rows)
end
modules["frontend/label"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local View = import("frontend/view")
local SIDE = 12
local BAR_W = 3
local BAR_H = 16
local Label = {}
local function renderDivider(mount, control)
local scope = mount.view.scope
local holder = Gui.stack(mount.parent, 0, { LayoutOrder = mount.order })
Gui.padding(holder, 10, 2, 0, 2)
local row = Gui.frame(holder, { Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 1 })
Gui.row(row, 10)
local left = Gui.frame(row, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1 })
Gui.row(left, Tokens.space.gap)
local bar = Gui.frame(left, { Size = UDim2.fromOffset(BAR_W, BAR_H), LayoutOrder = 1 })
Gui.corner(bar, Tokens.radius.round)
Paint.fill(scope, bar, "pink")
local heading = Text.new(scope, left, "", Tokens.text.part, "ink", { LayoutOrder = 2 })
View.text(mount.view, heading, control.name or control.text)
local rule = Gui.frame(row, { Size = UDim2.new(0, 16, 0, 1), LayoutOrder = 2 })
Gui.make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, rule)
Paint.fill(scope, rule, "ink", Tokens.alpha.lineStrong)
if control.name and control.text then
local hint = Text.new(scope, row, "", Tokens.text.note, "faint", { LayoutOrder = 3, TextXAlignment = Enum.TextXAlignment.Right })
View.text(mount.view, hint, control.text)
end
return holder
end
function Label.render(mount, control)
if control.divider then
return renderDivider(mount, control)
end
local scope = mount.view.scope
local holder = Gui.stack(mount.parent, 0, { LayoutOrder = mount.order })
local body = holder
if control.boxed then
body = Surface.card(scope, holder, nil, Tokens.radius.normal).frame
Gui.column(body)
end
Gui.padding(body, if control.boxed then 9 elseif mount.surface == "card" then 11 else 4, SIDE)
local base = if control.bold then Tokens.text.heading else Tokens.text.body
local style = if control.size then { face = base.face, size = control.size } else base
local label = Text.paragraph(scope, body, "", style, if control.accent then "pink" elseif control.bold then "ink" else "dim", {
TextXAlignment = if control.center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
RichText = true,
})
View.text(mount.view, label, control.text or control.name)
return holder
end
return table.freeze(Label)
end
modules["frontend/links"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Press = import("frontend/press")
local Text = import("frontend/text")
local SIDE = 12
local GAP = Tokens.space.hair
local FROM, TO = 0.14, 0.07







local Links = {}
local function widthOf(labels)
local total = 0
for _, label in labels do
total += Text.width(label, Tokens.text.link) + SIDE * 2 + GAP
end
return math.max(total - GAP, 0)
end
function Links.new(scope, parent, options)
local height = options.height
local width = widthOf(options.labels)
local root = Gui.frame(parent, { Size = UDim2.fromOffset(width, height) })
local pill = Gui.frame(root, { Size = UDim2.fromOffset(0, height), Visible = false, ZIndex = 1 })
Paint.fill(scope, pill, "ink")
Gui.corner(pill, Tokens.radius.normal)
Gui.make("UIGradient", {
Rotation = 90,
Transparency = NumberSequence.new(1 - FROM, 1 - TO),
}, pill)
local buttons = {}
local labels = {}
local spans = {}
local shares = {}
local x = 0
for i, value in options.labels do
local span = Text.width(value, Tokens.text.link) + SIDE * 2
local button = Gui.button(root, { Name = value, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(span, height), ZIndex = 2 })
Gui.corner(button, Tokens.radius.normal)
labels[i] = Text.new(scope, button, value, Tokens.text.link, "dim", {
AnchorPoint = Vector2.new(0.5, 0.5),
Position = UDim2.fromScale(0.5, 0.5),
})
buttons[i], spans[i], shares[i] = button, { from = x, to = x + span }, 0
x += span + GAP
end
local current, hovered = 0, 0
local fromX, fromW, toX, toW, drawX, drawW = 0, 0, 0, 0, 0, 0
local function tint(palette)
for i, label in labels do
label.TextColor3 = palette.dim:Lerp(palette.ink, shares[i])
end
end
local move = Motion.value(scope, 1, function(progress)
drawX, drawW = fromX + (toX - fromX) * progress, fromW + (toW - fromW) * progress
pill.Position = UDim2.fromOffset(drawX, 0)
pill.Size = UDim2.fromOffset(math.max(drawW, 0), height)
for i, span in spans do
shares[i] = math.clamp((math.min(drawX + drawW, span.to) - math.max(drawX, span.from)) / (span.to - span.from), 0, 1)
end
tint(Theme.current())
end)
Theme.paint(scope, tint)
local function glide(index, isInstant)
local span = spans[index]
pill.Visible = span ~= nil
if not span then
return
end
fromX, fromW = drawX, drawW
toX, toW = span.from, span.to - span.from
if isInstant or drawW == 0 then
fromX, fromW = toX, toW
Motion.set(move, 1)
else
Motion.set(move, 0)
Motion.to(move, 1, Tokens.time.glide, "glide")
end
end
for i, button in buttons do
Hover.watch(scope, button, function(isOver)
if isOver then
hovered = i
glide(i, false)
elseif hovered == i then
hovered = 0
task.defer(function()
if hovered == 0 and not scope.closed then
glide(current, false)
end
end)
end
end)
Press.driven(scope, button, nil, function(sunk)
labels[i].TextTransparency = Press.fade(0, sunk)
end)
Cleaner.add(scope, button.Activated:Connect(function()
options.onPick(i)
end))
end
return {
root = root,
buttons = buttons,
width = width,
select = function(index)
local isFirst = current == 0 and drawW == 0
current = index
if hovered == 0 then
glide(index, isFirst)
end
end,
}
end
return table.freeze(Links)
end
modules["frontend/list"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local View = import("frontend/view")
local SIDE = 12
local PADDING = 9
local List = {}
local function entry(mount, parent, item, order)
local view = mount.view
local scope = view.scope
local content = View.block(view, parent, order)
local card = Surface.card(scope, content)
Gui.column(card.frame)
local head = Gui.stack(card.frame, 2, { LayoutOrder = 1 })
Gui.padding(head, PADDING, SIDE)
View.text(view, Text.paragraph(scope, head, "", Tokens.text.card, "ink", { LayoutOrder = 1 }), item.title)
if item.text then
View.text(view, Text.paragraph(scope, head, "", Tokens.text.note, "faint", { LayoutOrder = 2 }), item.text)
end
if #item.controls > 0 then
local rows = Gui.stack(card.frame, 0, { LayoutOrder = 2 })
Surface.line(scope, rows, 0)
for i, control in item.controls do
mount.render(View.within(mount, rows, "card", i), control)
end
end
local show = item.show
if show then
local holder = content.Parent 
View.watch(view, function()
holder.Visible = show()
end)
end
end
function List.render(mount, control)
local root = Gui.stack(mount.parent, Tokens.space.gap, { LayoutOrder = mount.order })
if control.title then
Surface.label(mount.view.scope, root, control.title, 0)
end
for i, item in control.items do
entry(mount, root, item, i)
end
return root
end
return table.freeze(List)
end
modules["frontend/loading"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Bird = import("frontend/bird")
local Outline = import("frontend/outline")
local Paint = import("frontend/paint")
local Presence = import("frontend/presence")
local Screen = import("frontend/screen")
local Soft = import("frontend/soft")
local Text = import("frontend/text")
local WIDTH, HEIGHT = 300, 188
local BIRD = 58
local BAR = 4
local SIDE = 28
local GONE = 0.4





local Loading = {}
function Loading.new(title)
local scope = Cleaner.new()
local http = (Env.service("HttpService")) 
local screen = Screen.new(scope, http:GenerateGUID(false))
local holder = Gui.frame(screen, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDTH, HEIGHT), Visible = false })
local shadow = Soft.shadow(scope, holder)
local card = Gui.frame(holder, { Size = UDim2.fromScale(1, 1), ZIndex = 1 })
Paint.fill(scope, card, "bg")
Gui.corner(card, Tokens.radius.window)
Paint.edge(scope, card, "ink")
Outline.light(scope, card, { radius = Tokens.radius.window })
local column = Gui.frame(card, { Size = UDim2.fromScale(1, 1) })
Gui.column(column, Tokens.space.snug, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Center
Bird.new(scope, column, BIRD, { LayoutOrder = 1 }).play()
Text.new(scope, column, title, Tokens.text.title, "ink", { LayoutOrder = 2 })
local status = Text.new(scope, column, "", Tokens.text.note, "dim", { LayoutOrder = 3 })
local track = Gui.frame(column, { Size = UDim2.new(1, -SIDE * 2, 0, BAR), LayoutOrder = 4 })
Paint.fill(scope, track, "ink", Tokens.alpha.tagOn)
Gui.corner(track, Tokens.radius.round)
local fill = Gui.frame(track, { Size = UDim2.fromScale(0, 1) })
Paint.fill(scope, fill, "pink")
Gui.corner(fill, Tokens.radius.round)
local grow = Motion.value(scope, 0, function(share)
fill.Size = UDim2.fromScale(share, 1)
end)
local presence = Presence.new(scope, holder, card, shadow)
presence.set(true)
return {
setStatus = function(text)
status.Text = text
end,
setProgress = function(share)
Motion.to(grow, math.clamp(share, 0, 1), Tokens.time.hover, "expoOut")
end,
close = function()
presence.set(false)
task.delay(GONE, Cleaner.destroy, scope)
end,
}
end
return table.freeze(Loading)
end
modules["frontend/matrix"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Chip = import("frontend/chips/chip")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local View = import("frontend/view")
local NAMES = 0.34
local HEIGHT = 36
local SIDE = 12
local FOOT = 7
local Matrix = {}
local function line(parent, order, columns)
local row = Gui.frame(parent, { Size = UDim2.new(1, 0, 0, HEIGHT), LayoutOrder = order })
Gui.padding(row, 0, SIDE)
Gui.row(row)
local first = Gui.frame(row, { Size = UDim2.fromScale(NAMES, 1), LayoutOrder = 0 })
return first, function(index)
local cell = Gui.frame(row, { Size = UDim2.fromScale((1 - NAMES) / columns, 1), LayoutOrder = index })
Gui.row(cell, 0, Enum.HorizontalAlignment.Center)
return cell
end
end
function Matrix.render(mount, control)
local scope = mount.view.scope
local content = View.block(mount.view, mount.parent, mount.order)
local card = Surface.card(scope, content)
Gui.column(card.frame)
Gui.padding(card.frame, 0, 0, FOOT, 0)
local columns = #control.columns
local _, head = line(card.frame, 0, columns)
for i, name in control.columns do
Text.new(scope, head(i), Text.calm(name), Tokens.text.caps, "faint")
end
for rowIndex, row in control.rows do
local first, cell = line(card.frame, rowIndex, columns)
Text.new(scope, first, row.name, Tokens.text.row, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
for i, chip in row.cells do
local slot = cell(i)
if chip then
Chip.new(mount, slot, chip, 0)
end
end
end
return content.Parent 
end
return table.freeze(Matrix)
end
modules["frontend/mixer"] = function(...)
local import = ...
local Color = import("shared/color")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Field = import("frontend/field")
local Plane = import("frontend/mixer/plane")
local WIDTH = 214
local PADDING = 10
local SQUARE = 118
local BAR = 12
local SWATCH = 18
local HEIGHT = PADDING * 2 + SQUARE + BAR + SWATCH + Tokens.size.control + Tokens.space.snug * 3
local PRESETS = {
Color.rgb(255, 112, 154),
Color.rgb(142, 28, 68),
Color.rgb(255, 248, 240),
Color.rgb(255, 92, 92),
Color.rgb(255, 196, 80),
Color.rgb(110, 226, 140),
Color.rgb(90, 180, 255),
Color.rgb(170, 130, 255),
}
local Mixer = {}
local function hues()
local points = {}
for i = 0, 6 do
table.insert(points, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6 % 1, 1, 1)))
end
return ColorSequence.new(points)
end
local function build(scope, parent, start, change)
local hue, saturation, value = start:ToHSV()
local content = Gui.frame(parent, { Size = UDim2.fromScale(1, 1) })
Gui.padding(content, PADDING)
Gui.column(content, Tokens.space.snug)
local redraw
local function push()
redraw()
change(Color3.fromHSV(hue, saturation, value))
end
local square = Plane.new(scope, content, { height = SQUARE, order = 1, radius = Tokens.radius.small }, function(x, y)
saturation, value = x, 1 - y
push()
end)
Gui.make("UIGradient", { Transparency = NumberSequence.new(0, 1) }, Plane.layer(square.root, Color3.new(1, 1, 1)))
Gui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, Plane.layer(square.root, Color3.new()))
local bar = Plane.new(scope, content, { height = BAR, order = 2, radius = Tokens.radius.round }, function(x, _y)
hue = x
push()
end)
bar.root.BackgroundColor3 = Color3.new(1, 1, 1)
Gui.make("UIGradient", { Color = hues() }, bar.root)
local swatches = Gui.frame(content, { Size = UDim2.new(1, 0, 0, SWATCH), LayoutOrder = 3 })
Gui.row(swatches, (WIDTH - PADDING * 2 - SWATCH * #PRESETS) / (#PRESETS - 1))
for i, preset in PRESETS do
local swatch = Gui.button(swatches, { Size = UDim2.fromOffset(SWATCH, SWATCH), BackgroundTransparency = 0, BackgroundColor3 = preset, LayoutOrder = i })
Gui.corner(swatch, Tokens.radius.small)
swatch.Activated:Connect(function()
hue, saturation, value = preset:ToHSV()
push()
end)
end
local hex = Field.new(scope, content, {
width = WIDTH - PADDING * 2,
maxLength = 7,
order = 4,
onCommit = function(typed)
local parsed = Color.fromHex(typed)
if parsed then
hue, saturation, value = parsed:ToHSV()
push()
end
return parsed ~= nil
end,
})
redraw = function()
square.root.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
square.mark(saturation, 1 - value)
bar.mark(hue, 0.5)
hex.show(Color.toHex(Color3.fromHSV(hue, saturation, value)))
end
redraw()
end
function Mixer.open(host, anchor, holder, start, change)
host.openFlyout({
anchor = anchor,
holder = holder,
width = WIDTH,
height = HEIGHT,
build = function(scope, parent, _close)
build(scope, parent, start, change)
end,
})
end
return table.freeze(Mixer)
end
modules["frontend/mixer/plane"] = function(...)
local import = ...
local Pointer = import("backend/pointer")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local MARK = 12


local Plane = {}
function Plane.layer(parent, color)
local layer = Gui.frame(parent, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = color })
local corner = parent:FindFirstChildOfClass("UICorner")
Gui.corner(layer, if corner then corner.CornerRadius.Offset else 0)
return layer
end
function Plane.new(scope, parent, options, pick)
local root = Gui.button(parent, { Size = UDim2.new(1, 0, 0, options.height), BackgroundTransparency = 0, LayoutOrder = options.order })
Gui.corner(root, options.radius)
local knob = Gui.frame(root, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(MARK, MARK), ZIndex = 3 })
Gui.corner(knob, Tokens.radius.round)
local ring = Gui.stroke(knob, 2)
ring.Color = Color3.new(1, 1, 1)
local function follow(point)
local at = point - root.AbsolutePosition
local size = root.AbsoluteSize
pick(math.clamp(at.X / math.max(size.X, 1), 0, 1), math.clamp(at.Y / math.max(size.Y, 1), 0, 1))
end
Pointer.drag(scope, root, function(start)
follow(start)
return function(_offset, at)
follow(at)
end, nil
end)
return {
root = root,
mark = function(x, y)
knob.Position = UDim2.fromScale(x, y)
end,
}
end
return table.freeze(Plane)
end
modules["frontend/modal"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Reveal = import("frontend/reveal")
local Scroll = import("frontend/scroll")
local Soft = import("frontend/soft")
local FROM, CLOSE_TO = 0.95, 0.96
local MARGIN = 24








local Modals = {}
function Modals.new(scope, layer)
local current = nil
local backdrop = Gui.button(layer, { Name = "Backdrop", Size = UDim2.fromScale(1, 1), Selectable = false, Visible = false })
Cleaner.add(scope, backdrop)
Paint.fill(scope, backdrop, "shade", 0)
Gui.corner(backdrop, Tokens.radius.window)
Scroll.block(scope, backdrop, Tokens.rank.cover)
local dim = Motion.value(scope, 0, function(value)
backdrop.BackgroundTransparency = 1 - Tokens.alpha.backdrop * math.clamp(value, 0, 1)
end)
local function rest()
if not current then
backdrop.Visible = false
end
end
local stack = {}
local mountOrder = 0
local mount
local function drop(keepBackdrop)
local shown = current
if shown then
current = nil
shown.dismiss(keepBackdrop)
end
end
local function close(isForced, isAll)
local shown = current
if not shown or (shown.popup.isLocked and not isForced) then
return false
end
if isAll then
table.clear(stack)
end
local back = table.remove(stack)
drop(back ~= nil)
if back then
mount(back, true)
end
return true
end
backdrop.Activated:Connect(function()
close()
end)
function mount(popup, isRestoring)
local previous = current
if not isRestoring then
if popup.isOver and previous then
table.insert(stack, previous.popup)
elseif not popup.isOver then
table.clear(stack)
end
end
drop(true)
local own = Cleaner.new(scope)
local room = layer.AbsoluteSize / Gui.scaleOf(layer)
local size = Vector2.new(math.min(popup.width, room.X - MARGIN), math.min(popup.height, room.Y - MARGIN))
backdrop.Visible = true
backdrop.Interactable = true
mountOrder += 1
local holder = Gui.frame(backdrop, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size.X, size.Y), ZIndex = mountOrder })
Cleaner.add(own, holder)
local shadow = Soft.shadow(own, holder)
local sheet = Gui.button(holder, { Size = UDim2.fromScale(1, 1), Selectable = false, ZIndex = 1 })
Paint.fill(own, sheet, "bg")
Gui.corner(sheet, Tokens.radius.large)
Paint.edge(own, sheet, "ink")
local content = Gui.frame(sheet, { Size = UDim2.fromScale(1, 1) })
local show = Reveal.new(own, holder, sheet, true)
local closingScale = FROM
local share = Motion.value(own, 0, function(value)
local clamped = math.clamp(value, 0, 1)
show(clamped, closingScale + (1 - closingScale) * value)
shadow.ImageTransparency = 1 - Tokens.alpha.shadow * clamped
end)
local entry = {
scope = own,
popup = popup,
dismiss = function(keepBackdrop)
Gui.button(holder, { Name = "Shield", Size = UDim2.fromScale(1, 1), ZIndex = 5, Selectable = false })
if share.current >= 0.999 then
closingScale = CLOSE_TO
end
if not keepBackdrop then
backdrop.Interactable = false
Motion.to(dim, 0, Tokens.time.dialogOut, "powerIn", nil, rest)
end
Motion.to(share, 0, Tokens.time.dialogOut, "powerIn", nil, function()
Cleaner.destroy(own)
end)
end,
}
current = entry
popup.build(own, content, size, function()
if current == entry then
close(true)
end
end)
Motion.to(share, 1, Tokens.time.dialogIn, "expoOut")
Motion.to(dim, 1, Tokens.time.dialogIn, "expoOut")
end
return {
open = function(popup)
mount(popup, false)
end,
close = close,
shown = function()
return current ~= nil
end,
}
end
return table.freeze(Modals)
end
modules["frontend/nav"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Pointer = import("backend/pointer")
local Motion = import("backend/motion")
local Settings = import("backend/settings")
local Live = import("backend/live")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Text = import("frontend/text")
local Paint = import("frontend/paint")
local Hover = import("frontend/hover")
local Item = import("frontend/nav/item")
local Items = import("frontend/nav/items")
local RAIL = 36
local PADDING = 8
local WIDEN = 0.5
local INTRO = 0.25
local GRAB = 10
local WIDEST = 300
local TRAIL = 16
local HEAD_AT, NAME_MOST = 42, 90
local FIXED = { "Home", "Search", "Settings", "Collapse" }








local Nav = {}
function Nav.new(scope, parent, services, handlers)
local settings, options = services.settings, services.options
local root = Gui.frame(parent, { Name = "Nav", Position = UDim2.fromOffset(Tokens.space.snug, Tokens.space.snug), ZIndex = 3 })
Paint.fill(scope, root, "solid", Tokens.alpha.glass)
Gui.corner(root, Tokens.radius.large)
local edge = Paint.edge(scope, root, "ink")
local inner = Gui.frame(root, { Position = UDim2.fromOffset(PADDING, 0), Size = UDim2.new(1, -PADDING * 2, 1, 0), ClipsDescendants = true })
local widened = Signal.new()
local function expanded()
return if settings.values.compactSidebar then 0 else 1
end
local label = nil
local items = {}
local share = expanded()
local function least()
local longest = 0
for _, label in FIXED do
longest = math.max(longest, Item.labelAt + Text.width(label, Tokens.text.row))
end
for _, page in services.schema.pages do
longest = math.max(longest, Item.labelAt + Text.width(page.label, Tokens.text.row))
end
local name = math.min(Text.width(services.account.info.name or Live.player().DisplayName, Tokens.text.row), NAME_MOST)
longest = math.max(longest, HEAD_AT + Text.width(options.title, Tokens.text.brand), HEAD_AT + name)
return math.min(math.ceil(longest) + TRAIL + PADDING * 2, WIDEST)
end
local function opened()
return math.clamp(settings.values.sidebarWidth, least(), WIDEST)
end
local function width()
return RAIL + PADDING * 2 + (math.max(opened(), RAIL + PADDING * 2) - RAIL - PADDING * 2) * share
end
local handle = Gui.button(root, { Name = "Resize", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(1, 0, 0, Tokens.radius.large), Size = UDim2.new(0, GRAB, 1, -Tokens.radius.large * 2), ZIndex = 5, Selectable = false })
Hover.outline(scope, handle, edge)
Pointer.drag(scope, handle, function(_start)
local from, unit = width(), Gui.scaleOf(root)
return function(offset)
Settings.set(settings, "sidebarWidth", math.floor(math.clamp(from + offset.X / unit, least(), WIDEST) + 0.5))
end, nil
end)
local function fit()
root.Size = UDim2.new(0, width(), 1, -Tokens.space.snug * 2)
handle.Visible = share > 0.99
for _, item in items do
item.setLabelled(share)
end
if label then
label(share)
end
Signal.fire(widened, width())
end
local grow = Motion.value(scope, share, function(value)
share = value
fit()
end)
local pill = Gui.frame(inner, { Size = UDim2.new(1, 0, 0, Item.height), Visible = false, ZIndex = 1 })
Paint.fill(scope, pill, "ink", Tokens.alpha.tagOn)
Gui.corner(pill, Tokens.radius.normal)
local glide = Motion.value(scope, 0, function(y)
pill.Position = UDim2.fromOffset(0, y)
end)
local selected = ""
local function select(id, isRebuilt)
local isFirst = not pill.Visible
selected = id
for key, item in items do
item.setActive(key == id, isRebuilt)
end
local item = items[id]
pill.Visible = item ~= nil
if item then
pill.Size = item.root.Size
local y = item.root.Position.Y.Offset
if isFirst then
Motion.set(glide, y)
else
Motion.to(glide, y, Tokens.time.glide, "glide")
end
end
end
local built = Cleaner.new(scope)
local arrange = nil
local function tallness()
return math.floor(root.AbsoluteSize.Y / Gui.scaleOf(root) + 0.5)
end
local introUntil = nil
local function rebuild()
Cleaner.destroy(built)
built = Cleaner.new(scope)
local now = os.clock()
local ends = introUntil or now + INTRO
introUntil = ends
items, arrange, label = Items.build(built, inner, services, handlers, function()
Settings.set(settings, "compactSidebar", not settings.values.compactSidebar)
end, now <= ends)
if arrange then
arrange(tallness())
end
fit()
select(selected, true)
end
Signal.connect(scope, services.account.changed, function(_info)
fit()
end)
Signal.connect(scope, settings.changed, function(key)
if key == "sidebarWidth" then
fit()
elseif key == "compactSidebar" then
Motion.to(grow, expanded(), WIDEN, "expoOut", nil, function()
if arrange then
arrange(tallness())
end
end)
end
end)
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
local height = tallness()
if arrange and not grow.isRunning and height > 0 then
arrange(height)
local item = items[selected]
if item then
Motion.set(glide, item.root.Position.Y.Offset)
pill.Size = item.root.Size
end
end
end)
fit()
return { root = root, width = width, widened = widened, select = select, rebuild = rebuild }
end
return table.freeze(Nav)
end
modules["frontend/nav/item"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Icons = import("frontend/icons")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local ICON = 16
local LABEL = 34







local Item = {}
Item.height = 36
Item.labelAt = LABEL
function Item.new(scope, parent, options)
local root = Gui.button(parent, { Name = options.id, Position = UDim2.fromOffset(0, options.y), Size = UDim2.new(1, 0, 0, options.height or Item.height), ZIndex = 2 })
Gui.corner(root, Tokens.radius.normal)
local icon = Icons.new(scope, root, options.icon, "dim", ICON, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) })
local label = Text.new(scope, root, options.label, Tokens.text.row, "dim", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, LABEL, 0.5, 0), Visible = false })
local hover = nil
local active = nil
local function draw(_share, palette)
local over = if hover then hover.current else 0
local on = if active then active.current else 0
local colour = palette.dim:Lerp(palette.ink, math.max(over, on))
icon.ImageColor3 = colour
label.TextColor3 = colour
root.BackgroundColor3 = palette.ink
root.BackgroundTransparency = 1 - Tokens.alpha.ghost * over * (1 - on)
end
hover = Hover.driven(scope, root, draw)
active = Paint.driven(scope, 0, draw)
root.Activated:Connect(options.onClick)
return {
root = root,
setActive = function(isActive, isInstant)
if isInstant then
Motion.set(active , if isActive then 1 else 0)
return
end
Motion.to(active , if isActive then 1 else 0, Tokens.time.hover, "css")
end,
setLabelled = function(share)
label.Visible = share > 0.02
label.TextTransparency = 1 - share
end,
setIcon = function(name)
Icons.set(icon, name)
end,
}
end
return table.freeze(Item)
end
modules["frontend/nav/items"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Live = import("backend/live")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Avatar = import("frontend/avatar")
local Bird = import("frontend/bird")
local Hover = import("frontend/hover")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local Item = import("frontend/nav/item")
local LOGO_WIDTH = 28
local STEP = 39
local MIDDLE = 18
local TIGHTEST = 30
local SMALLEST = 18
local FIXED, FIXED_TIGHT = 200, 110
local SEPARATOR = 9
local AVATAR = 30
local NAME_GAP = 8
local SETTLE = 0.2
local Items = {}
local function logo(scope, parent, pick, title, isIntro)
local button = Gui.button(parent, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 34) })
Cleaner.add(scope, button)
local bird = Bird.new(scope, button, LOGO_WIDTH, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, MIDDLE, 0.5, 0) })
local words = Text.new(scope, button, title, Tokens.text.brand, "ink", {
AnchorPoint = Vector2.new(0, 0.5),
Position = UDim2.new(0, MIDDLE + LOGO_WIDTH / 2 + NAME_GAP, 0.5, 0),
AutomaticSize = Enum.AutomaticSize.Y,
Size = UDim2.new(1, -(MIDDLE + LOGO_WIDTH / 2 + NAME_GAP * 2), 0, 0),
TextTruncate = Enum.TextTruncate.AtEnd,
})
Hover.watch(scope, button, function(isOver)
if isOver then
bird.play()
end
end)
button.Activated:Connect(function()
pick("home")
end)
if isIntro then
bird.play()
end
return words
end
function Items.build(
scope,
parent,
services,
handlers,
collapse,
isIntro
)
local items = {}
local function add(id, icon, label, onClick)
local item = Item.new(scope, parent, {
id = id,
icon = icon,
label = label,
y = 0,
onClick = onClick or function()
handlers.pick(id)
end,
})
Cleaner.add(scope, item.root)
items[id] = item
return item
end
local function line()
local frame = Surface.line(scope, parent)
frame.Size = UDim2.new(1, -8, 0, 1)
Cleaner.add(scope, frame)
return frame
end
local brand = logo(scope, parent, handlers.pick, services.options.title, isIntro)
local home = if services.schema.byName.Home then add("home", "home", "Home") else nil
local search = add("search", "search", "Search")
local account = Gui.button(parent, { Size = UDim2.new(1, 0, 0, AVATAR) })
Cleaner.add(scope, account)
Avatar.new(scope, account, services.account, AVATAR, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(MIDDLE, 0) })
local name = Text.new(scope, account, "", Tokens.text.row, "ink", {
AnchorPoint = Vector2.new(0, 0.5),
Position = UDim2.new(0, MIDDLE + AVATAR / 2 + NAME_GAP, 0.5, 0),
AutomaticSize = Enum.AutomaticSize.Y,
Size = UDim2.new(1, -(MIDDLE + AVATAR / 2 + NAME_GAP * 2), 0, 0),
TextTruncate = Enum.TextTruncate.AtEnd,
})
local function show(info)
name.Text = info.name or Live.player().DisplayName
end
Signal.connect(scope, services.account.changed, show)
show(services.account.info)
account.Activated:Connect(function()
handlers.pick("home")
end)
local aboveAccount = line()
local panel = add("collapse", "panel", "Collapse", collapse)
local gear = add("settings", "gear", "Settings")
local aboveGear = line()
local pages = {}
for _, page in services.schema.pages do
if not page.isHome and not page.isLate then
table.insert(pages, page)
end
end
for _, page in services.schema.pages do
if page.isLate then
table.insert(pages, page)
end
end
local entries = {}
local groups = 0
local lastGroup = nil
for _, page in pages do
local divider = nil
if page.group ~= lastGroup then
groups += 1
lastGroup = page.group
divider = line()
end
table.insert(entries, { item = add(`page:{page.name}`, page.icon, page.label), divider = divider })
end
local holder = nil
local blockScope = nil
local blockHeight = 0
local ticket = 0
local function fill(top, room)
local block = handlers.block
local height = if block and not services.settings.values.compactSidebar and room > STEP then math.floor(room - SEPARATOR * 2) else 0
if holder then
holder.Position = UDim2.fromOffset(0, top + SEPARATOR)
end
ticket += 1
if height == blockHeight then
return
end
local mine = ticket
local function draw()
if mine ~= ticket or scope.closed then
return
end
blockHeight = height
if blockScope then
Cleaner.destroy(blockScope)
holder = nil
end
if not block or height <= 0 then
return
end
local own = Cleaner.new(scope)
blockScope = own
local frame = Gui.frame(parent, { Position = UDim2.fromOffset(0, top + SEPARATOR), Size = UDim2.new(1, 0, 0, height) })
Cleaner.add(own, frame)
holder = frame
block(own, frame, parent.AbsoluteSize.X / Gui.scaleOf(parent), height)
end
if blockScope then
task.delay(SETTLE, draw)
else
draw()
end
end
local function put(item, y)
item.Position = UDim2.fromOffset(0, y)
end
local function arrange(height)
local isTight = height < FIXED + #pages * STEP
local tall = if isTight then math.clamp(math.floor((height - FIXED_TIGHT) / (#pages + 2)) - 1, SMALLEST, Item.height) else Item.height
local stride = if isTight then tall + 1 else STEP
local gap = if isTight then 0 else SEPARATOR
for _, item in items do
item.root.Size = UDim2.new(1, 0, 0, tall)
end
local top = 52
if home then
put(home.root, top)
top += stride
end
put(search.root, top)
top += stride
local bottom = height - AVATAR - 28
put(account, bottom + 8)
aboveAccount.Position = UDim2.fromOffset(4, bottom - 1)
panel.root.Visible = not isTight
aboveGear.Visible = not isTight
if isTight then
bottom -= stride
put(gear.root, bottom)
else
bottom -= STEP + SEPARATOR - 2
put(panel.root, bottom)
bottom -= STEP
put(gear.root, bottom)
bottom -= SEPARATOR
aboveGear.Position = UDim2.fromOffset(4, bottom + 3)
end
local room = bottom - top - groups * gap
local step = math.clamp(math.floor(room / math.max(#pages, 1)), if isTight then SMALLEST else TIGHTEST, stride)
local span = (#entries - 1) * step + math.max(groups - 1, 0) * gap + tall
local lead = if services.content.sidebar then 0 else math.max(math.floor((bottom - top - gap - 3 - span) / 2 + 0.5), if isTight then 0 else -3)
for i, entry in entries do
local divider = entry.divider
if divider then
divider.Visible = not isTight
divider.Position = UDim2.fromOffset(4, top + 2)
top += gap
end
if i == 1 then
top += lead
end
put(entry.item.root, top)
top += step
end
fill(top, bottom - top)
end
local function label(share)
for _, words in { brand, name } do
words.Visible = share > 0.02
words.TextTransparency = 1 - share
end
end
return items, arrange, label
end
return table.freeze(Items)
end
modules["frontend/notices"] = function(...)
local import = ...
local Discord = import("backend/discord")
local Keys = import("backend/keys")
local Seen = import("backend/seen")
local KEYBIND_WAIT = 7
local THANKS = { "Join the discord server if you need help", "or want to suggest/report stuff", "this will show only once" }

local Notices = {}
local function menuLines(services)
local key = Keys.short(services.settings.values.keybind)
return { `Press {key} to hide or show the menu`, "this will show only once" }
end
local function list(services, host)
local options = services.options
local found = {}
local welcome = options.welcome
if welcome then
local lines = table.clone(welcome.lines or {})
table.insert(lines, welcome.footer or "this will show only once")
table.insert(found, {
marker = "welcome_seen",
dialog = function(finish)
return { title = welcome.heading or welcome.title or options.title, lines = lines, confirm = "Continue", onConfirm = finish, isLocked = true, width = welcome.width }
end,
})
end
local notice = options.updateNotice
if notice then
table.insert(found, {
marker = "update_seen",
dialog = function(finish)
return { title = notice.title or `Updated to V{options.version}`, lines = notice.items, confirm = "Close", onConfirm = finish, isLocked = true }
end,
})
end
if options.thanks and options.discord ~= "" then
table.insert(found, {
marker = "thanks_seen",
dialog = function(finish)
return {
title = "Thank you for using my scripts :)",
lines = THANKS,
confirm = "Join Server",
cancel = "Close",
isLocked = true,
onConfirm = function()
finish()
host.join()
end,
onCancel = finish,
}
end,
})
end
table.insert(found, {
marker = "keybind_seen",
dialog = function(finish)
return { title = "Hide and show the menu", lines = menuLines(services), confirm = "Close", onConfirm = finish, isLocked = true, wait = KEYBIND_WAIT }
end,
})
return found
end
function Notices.run(services, host)
local options = services.options
local record = Seen.open(options.folder, options.version)
if options.firstRunInvite and options.discord ~= "" and not record.has("discord_opened") and record.mark("discord_opened") then
Discord.join(options.discord)
end
local pending = {}
for _, notice in list(services, host) do
if not record.has(notice.marker) then
table.insert(pending, notice)
end
end
local function show(index)
local notice = pending[index]
if notice then
host.openPopup("dialog", notice.dialog(function()
record.mark(notice.marker)
show(index + 1)
end))
end
end
show(1)
end
return table.freeze(Notices)
end
modules["frontend/notify/badge"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Icons = import("frontend/icons")
local SIZE = 32
local ICON = 15
local TINT = 0.16
local FROM_SCALE = 0.5
local POP, DELAY = 0.5, 0.08


local ICONS = table.freeze({ on = "check", off = "close", info = "bell" })
local Badge = {}
Badge.size = SIZE
function Badge.tone(kind)
return if kind == "off" then "dim" else "pink"
end
function Badge.new(scope, parent, position, kind)
local holder = Gui.frame(parent, { Position = position, Size = UDim2.fromOffset(SIZE, SIZE) })
local tile = Gui.frame(holder, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) })
Gui.corner(tile, Tokens.radius.normal)
local scale = Gui.scale(tile)
scale.Name = Gui.passing
local images = {}
for name, icon in ICONS do
images[name] = Icons.new(scope, tile, icon, Badge.tone(name), ICON, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
end
local function draw(palette)
local color = (palette )[Badge.tone(kind)] 
tile.BackgroundColor3 = color
tile.BackgroundTransparency = 1 - TINT
for name, image in images do
image.Visible = name == kind
end
end
Theme.paint(scope, draw)
local size = Motion.value(scope, 1, function(value)
scale.Scale = value
end)
return {
pop = function()
Motion.set(size, FROM_SCALE)
Motion.to(size, 1, POP, "glide", DELAY)
end,
}
end
return table.freeze(Badge)
end
modules["frontend/notify/card"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Reveal = import("frontend/reveal")
local Soft = import("frontend/soft")
local Text = import("frontend/text")
local Badge = import("frontend/notify/badge")
local Timer = import("frontend/notify/timer")
local WIDTH = 292
local PAD = 12
local LINE_GAP = 3
local FOOT = 5
local ENTER, LEAVE, GLIDE = 0.55, 0.24, 0.5
local SLIDE_IN, SLIDE_OUT = 56, 36
local FROM_SCALE = 0.9
local FILL = 0.98
local SHADOW = 0.35
local LEFT = PAD + Badge.size + PAD
local INNER = WIDTH - LEFT - PAD














local Card = {}
function Card.new(scope, layers, options)
local own = Cleaner.new(scope)
local corner = Vector2.new(if options.isRight then 1 else 0, if options.isBottom then 1 else 0)
local toward = if options.isBottom then -1 else 1
local under = Gui.frame(layers.back, { AnchorPoint = corner })
local holder = Gui.button(layers.front, { AnchorPoint = corner, Selectable = false })
Cleaner.add(own, under)
Cleaner.add(own, holder)
local shadow = Soft.shadow(own, under, SHADOW)
local body = Gui.frame(holder, { Size = UDim2.fromScale(1, 1) })
local content = Gui.frame(body, { Size = UDim2.fromScale(1, 1) })
Paint.fill(own, content, "sheet", FILL)
Gui.corner(content, Tokens.radius.large)
local rim = Paint.edge(own, content, "ink")
local badge = Badge.new(own, content, UDim2.fromOffset(PAD, PAD), options.kind)
local titleHeight = Text.size(Tokens.text.row)
local title = Text.new(own, content, options.title, Tokens.text.row, "ink", {
AutomaticSize = Enum.AutomaticSize.None,
Size = UDim2.fromOffset(INNER, titleHeight),
TextTruncate = Enum.TextTruncate.AtEnd,
})
local note = Text.paragraph(own, content, "", Tokens.text.note, "dim", { AutomaticSize = Enum.AutomaticSize.None })
local timer = Timer.new(own, content, PAD)
local height = 0
local function write(value)
local lines = Text.height(value, Tokens.text.note, INNER)
local block = titleHeight + LINE_GAP + lines
local space = math.max(Badge.size, block)
local top = PAD + math.floor((space - block) / 2)
title.Position = UDim2.fromOffset(LEFT, top)
note.Position = UDim2.fromOffset(LEFT, top + titleHeight + LINE_GAP)
note.Size = UDim2.fromOffset(INNER, lines)
note.Text = value
height = PAD * 2 + space + FOOT
holder.Size = UDim2.fromOffset(WIDTH, height)
under.Size = holder.Size
end
write(options.note)
local show = Reveal.new(own, body, content, true)
local side = if options.isRight then 1 else -1
local slide = SLIDE_IN
local share = Motion.value(own, 0, function(value)
local shown = math.clamp(value, 0, 1)
shadow.ImageTransparency = 1 - SHADOW * shown
show(shown, FROM_SCALE + (1 - FROM_SCALE) * value, slide * side * (1 - value))
end)
local isPlaced = false
local spot = Motion.value(own, 0, function(offset)
holder.Position = UDim2.new(corner.X, 0, corner.Y, math.floor(offset + 0.5) * toward)
under.Position = holder.Position
end)
local isLeaving = false
local function dismiss()
if isLeaving then
return
end
isLeaving = true
slide = SLIDE_OUT
timer.stop()
options.closed()
Motion.to(share, 0, LEAVE, "powerIn", nil, function()
Cleaner.destroy(own)
end)
end
Hover.driven(own, holder, function(over, palette)
rim.Color = palette.ink:Lerp(palette.pink, over)
rim.Transparency = 1 - (Tokens.alpha.line + (Tokens.alpha.lineStrong - Tokens.alpha.line) * over)
end)
Hover.watch(own, holder, function(isOver)
if isLeaving then
return
elseif isOver then
timer.pause()
else
timer.resume()
end
end)
holder.Activated:Connect(dismiss)
Motion.to(share, 1, ENTER, "expoOut")
badge.pop()
timer.start(options.kind, dismiss)
return {
place = function(offset)
if isPlaced then
Motion.to(spot, offset, GLIDE, "glide")
else
isPlaced = true
Motion.set(spot, offset)
end
end,
height = function()
return height
end,
dismiss = dismiss,
}
end
Card.width = WIDTH
return table.freeze(Card)
end
modules["frontend/notify"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Cleaner = import("backend/cleaner")
local Tokens = import("shared/tokens")
local Announce = import("frontend/announce")
local Card = import("frontend/notify/card")
local MARGIN = 16
local MOST = 4
local MARK_REACH = 60
local SHIFT = 0.45
local LAYER = 30

local Notify = {}
local function kindOf(note)
return if note == Announce.on then "on" elseif note == Announce.off then "off" else "info"
end
function Notify.new(scope, screen, services)
local settings = services.settings
local anchor = Gui.frame(screen, { Name = "Notice", ZIndex = LAYER })
local scale = Gui.scale(anchor, settings.values.scale)
local layers = { back = Gui.frame(anchor), front = Gui.frame(anchor, { ZIndex = 2 }) }
local live = {}
local isRight, isBottom = true, true
local function arrange()
local offset = 0
for i = #live, 1, -1 do
local card = live[i]
card.place(offset)
offset += card.height() + Tokens.space.gap
end
end
local left, down = UDim.new(1, -MARGIN), UDim.new(1, 0)
local drop = Motion.value(scope, -MARGIN, function(offset)
anchor.Position = UDim2.new(left, UDim.new(down.Scale, math.floor(offset + 0.5)))
end)
local mark = nil
local isPlaced = false
local function reach()
local found = mark
if not found or not found.Visible then
return MARGIN
end
local view = screen.AbsoluteSize
local at, size = found.AbsolutePosition - screen.AbsolutePosition, found.AbsoluteSize
local wide = Card.width * settings.values.scale
local from = if isRight then view.X - MARGIN - wide else MARGIN
if at.X >= from + wide or at.X + size.X <= from then
return MARGIN
end
if isBottom then
return if at.Y + size.Y > view.Y - MARGIN - MARK_REACH then math.ceil(view.Y - at.Y) + Tokens.space.gap else MARGIN
end
return if at.Y < MARGIN + MARK_REACH then math.ceil(at.Y + size.Y) + Tokens.space.gap else MARGIN
end
local function move()
local corner = tostring(settings.values.notifyCorner)
isRight = string.find(corner, "Left") == nil
isBottom = string.find(corner, "Top") == nil
local x = UDim.new(if isRight then 1 else 0, if isRight then -MARGIN else MARGIN)
local y = UDim.new(if isBottom then 1 else 0, 0)
local edge = reach()
local target = if isBottom then -edge else edge
local isMoved = x ~= left or y ~= down
left, down = x, y
if isMoved or not isPlaced then
isPlaced = true
Motion.set(drop, target)
else
Motion.to(drop, target, SHIFT, "expoOut")
end
end
local function watch(child)
if child.Name ~= "Watermark" or not child:IsA("GuiObject") then
return
end
mark = child
Cleaner.add(scope, child:GetPropertyChangedSignal("AbsolutePosition"):Connect(move))
Cleaner.add(scope, child:GetPropertyChangedSignal("AbsoluteSize"):Connect(move))
Cleaner.add(scope, child:GetPropertyChangedSignal("Visible"):Connect(move))
move()
end
Cleaner.add(scope, screen.ChildAdded:Connect(watch))
local function clear()
for i = #live, 1, -1 do
live[i].dismiss()
end
end
move()
Signal.connect(scope, settings.changed, function(key)
if key == "scale" then
scale.Scale = settings.values.scale
move()
elseif key == "watermark" then
move()
elseif key == "notifyCorner" then
clear()
move()
end
end)
local pending = {}
local function pushToast(title, note)
if scope.closed then
return
end
if #live >= MOST then
live[1].dismiss()
end
local card
card = Card.new(scope, layers, {
title = if note then title else services.options.title,
note = note or title,
kind = kindOf(note),
isRight = isRight,
isBottom = isBottom,
closed = function()
local index = table.find(live, card)
if index then
table.remove(live, index)
arrange()
end
end,
})
table.insert(live, card)
arrange()
end
Cleaner.add(scope, task.spawn(function()
while not scope.closed do
if #pending > 0 then
local nextItem = table.remove(pending, 1)
if nextItem then
pcall(pushToast, nextItem.title, nextItem.note)
end
else
task.wait(0.03)
end
end
end))
return {
say = function(title, note)
table.insert(pending, { title = title, note = note })
end,
}
end
return table.freeze(Notify)
end
modules["frontend/notify/timer"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Badge = import("frontend/notify/badge")
local STAY = 3.4
local HEIGHT = 2
local RISE = 5
local TAIL = 0.9
local TRACK = 0.07






local Timer = {}
function Timer.new(scope, parent, inset)
local track = Gui.frame(parent, {
AnchorPoint = Vector2.new(0, 1),
Position = UDim2.new(0, inset, 1, -RISE),
Size = UDim2.new(1, -inset * 2, 0, HEIGHT),
Visible = not Motion.isCalm(),
})
Paint.fill(scope, track, "ink", TRACK)
Gui.corner(track, Tokens.radius.round)
local fill = Gui.frame(track, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0 })
Gui.corner(fill, Tokens.radius.round)
Gui.make("UIGradient", { Transparency = NumberSequence.new(TAIL, 0) }, fill)
local tone = "pink"
local function draw(palette)
local color = (palette )[tone] 
fill.BackgroundColor3 = color
end
Theme.paint(scope, draw)
local left = Motion.value(scope, 1, function(value)
fill.Size = UDim2.fromScale(value, 1)
end)
local remaining = STAY
local since = nil
local finished = function() end
local ticket = 0
local isHeld = false
local function run()
if since or scope.closed then
return
end
since = os.clock()
ticket += 1
local mine = ticket
Motion.to(left, 0, remaining, "linear")
task.delay(remaining, function()
if mine == ticket and not scope.closed then
finished()
end
end)
end
local function halt()
local began = since
if not began then
return
end
since = nil
ticket += 1
remaining = math.max(remaining - (os.clock() - began), 0)
Motion.set(left, remaining / STAY)
end
return {
start = function(kind, done)
halt()
tone = Badge.tone(kind)
draw(Theme.current())
finished = done
remaining = STAY
Motion.set(left, 1)
if not isHeld then
run()
end
end,
pause = function()
isHeld = true
halt()
end,
resume = function()
isHeld = false
run()
end,
stop = halt,
}
end
return table.freeze(Timer)
end
modules["frontend/opener"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Bird = import("frontend/bird")
local Outline = import("frontend/outline")
local Paint = import("frontend/paint")
local Press = import("frontend/press")
local SIZE = 44
local MARGIN = 16
local TOP = 60
local EDGE = 6
local LOGO = 26
local DEPTH = 0.95
local RELEASE = 0.25
local DRAG_MOUSE = 6
local DRAG_TOUCH = 10
local RATE = 24
local SETTLED = 0.45
local Opener = {}
function Opener.new(scope, screen, shown, open)
local userInput = Env.service("UserInputService")
if not userInput.TouchEnabled then
return
end
local button = Gui.button(screen, { Name = "Opener", Position = UDim2.fromOffset(MARGIN, TOP), Size = UDim2.fromOffset(SIZE, SIZE), ZIndex = 20 })
local back = Press.back(button, Tokens.radius.normal)
local scale = Gui.scale(back)
Paint.fill(scope, back, "solid", Tokens.alpha.glass)
Paint.edge(scope, back, "ink")
Outline.light(scope, back, { radius = Tokens.radius.normal })
Bird.new(scope, back, LOGO, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 2 }).play()
local press = Motion.value(scope, 0, function(sunk)
scale.Scale = 1 - (1 - DEPTH) * sunk
end)
local current = Vector2.new(MARGIN, TOP)
local aim = current
local isHeld = false
local isDragging = false
local active = nil
local glide = nil
local function bound(target)
local view = screen.AbsoluteSize
local maxX = math.max(EDGE, view.X - SIZE - EDGE)
local maxY = math.max(EDGE, view.Y - SIZE - EDGE)
return Vector2.new(math.clamp(target.X, EDGE, maxX), math.clamp(target.Y, EDGE, maxY))
end
local function put(at)
current = at
button.Position = UDim2.fromOffset(math.floor(at.X + 0.5), math.floor(at.Y + 0.5))
end
local function stopGlide()
local own = glide
if own then
glide = nil
Cleaner.destroy(own)
end
end
local function startGlide()
if glide then
return
end
local own = Cleaner.new(scope)
glide = own
Motion.loop(own, function(_now, dt)
local nextAt = current:Lerp(aim, 1 - math.exp(-RATE * dt))
if (aim - nextAt).Magnitude < SETTLED then
nextAt = aim
end
put(nextAt)
if not isHeld and nextAt == aim then
stopGlide()
end
end)
end
local function cancel()
local own = active
if own then
active = nil
Cleaner.destroy(own)
end
isHeld = false
isDragging = false
stopGlide()
put(bound(aim))
aim = current
Motion.set(press, 0)
end
Cleaner.add(scope, button.InputBegan:Connect(function(input)
if active or not button.Visible or not Pointer.isPress(input) then
return
end
local own = Cleaner.new(scope)
active = own
isHeld = true
isDragging = false
local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
local limit = if isMouse then DRAG_MOUSE else DRAG_TOUCH
local start = Vector2.new(input.Position.X, input.Position.Y)
local origin = current
aim = current
Motion.to(press, 1, Tokens.time.press, "ease")
Cleaner.add(own, userInput.InputChanged:Connect(function(changed)
if changed ~= input and not (isMouse and changed.UserInputType == Enum.UserInputType.MouseMovement) then
return
end
local delta = Vector2.new(changed.Position.X, changed.Position.Y) - start
if not isDragging and delta.Magnitude >= limit then
isDragging = true
Motion.to(press, 0, RELEASE, "sine")
startGlide()
end
if isDragging then
aim = bound(origin + delta)
end
end))
Cleaner.add(own, userInput.InputEnded:Connect(function(ended)
if ended ~= input and not (isMouse and ended.UserInputType == Enum.UserInputType.MouseButton1) then
return
end
local delta = Vector2.new(ended.Position.X, ended.Position.Y) - start
local dragged = isDragging or delta.Magnitude >= limit
if dragged then
aim = bound(origin + delta)
startGlide()
end
active = nil
isHeld = false
isDragging = false
Cleaner.destroy(own)
Motion.to(press, 0, RELEASE, "sine")
if not dragged and button.Visible then
open()
end
end))
end))
Cleaner.add(scope, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
if not isHeld then
stopGlide()
aim = bound(aim)
put(aim)
end
end))
Signal.connect(scope, shown, function(isShown)
if isShown then
cancel()
end
button.Visible = not isShown
end)
end
return table.freeze(Opener)
end
modules["frontend/outline/comet"] = function(...)




local STOPS = {
{ at = 0.64, alpha = 0, mix = 0 },
{ at = 0.73, alpha = 0.42, mix = 0 },
{ at = 0.82, alpha = 0.9, mix = 0 },
{ at = 0.86, alpha = 1, mix = 1 },
{ at = 0.895, alpha = 0.5, mix = 1 },
{ at = 0.93, alpha = 0, mix = 1 },
}
local sin, cos, tan, atan = math.sin, math.cos, math.tan, math.atan
local MINIMUM_GAP = 0.001
local function sample(turn, twin)
local at = if twin then turn % 0.5 + 0.5 else turn % 1
for i = 2, #STOPS do
local left, right = STOPS[i - 1], STOPS[i]
if at >= left.at and at <= right.at then
local share = (at - left.at) / (right.at - left.at)
return left.alpha + (right.alpha - left.alpha) * share, left.mix + (right.mix - left.mix) * share
end
end
return 0, 0
end
local function span(edge, aspect)
local corner = atan(aspect) / (2 * math.pi)
if edge == "top" then
return -corner, corner
elseif edge == "right" then
return corner, 0.5 - corner
elseif edge == "bottom" then
return 0.5 - corner, 0.5 + corner
end
return 0.5 + corner, 1 - corner
end
local function place(edge, turn, aspect)
local angle = turn * 2 * math.pi
if edge == "top" then
return 0.5 + tan(angle) / (2 * aspect)
elseif edge == "bottom" then
return 0.5 - tan(angle) / (2 * aspect)
end
local slope = aspect * cos(angle) / (2 * sin(angle))
return if edge == "right" then 0.5 - slope else 0.5 + slope
end
local function points(edge, rotation, look)
local from, to = span(edge, look.aspect)
local found = {}
local function add(turn)
local alpha, mix = sample(turn - rotation, look.twin)
table.insert(found, { at = math.clamp(place(edge, turn, look.aspect), 0, 1), alpha = alpha, mix = mix })
end
add(from)
add(to)
for _, stop in STOPS do
for copy = 0, if look.twin then 1 else 0 do
local turn = (stop.at - copy * 0.5 + rotation - from) % 1 + from
if turn < to then
add(turn)
end
end
end
table.sort(found, function(a, b)
return a.at < b.at
end)
return found
end
local Comet = {}
function Comet.strip(edge, rotation, look)
local transparency = {}
local color = {}
local list = points(edge, rotation, look)
local last = -1
local isLit = false
for i, point in list do
local at = if i == 1 then 0 elseif i == #list then 1 else point.at
if at - last < MINIMUM_GAP or (i < #list and 1 - at < MINIMUM_GAP) then
continue
end
last = at
isLit = isLit or point.alpha > 0
table.insert(transparency, NumberSequenceKeypoint.new(at, 1 - point.alpha * look.opacity))
table.insert(color, ColorSequenceKeypoint.new(at, look.tail:Lerp(look.head, point.mix)))
end
if not isLit then
return nil
end
return { transparency = NumberSequence.new(transparency), color = ColorSequence.new(color) }
end
return table.freeze(Comet)
end
modules["frontend/outline"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Shown = import("frontend/shown")
local Comet = import("frontend/outline/comet")
local STEPS = 360
local RESTING_STEP = 40
local LAYER = 20



local EDGES = { "top", "right", "bottom", "left" }
local Outline = {}
local function band(root, edge, radius, thickness)
local clip = Gui.frame(root, { ClipsDescendants = true })
local inner = Gui.frame(clip)
Gui.corner(inner, math.max(radius - thickness, 0))
local stroke = Gui.stroke(inner, thickness)
stroke.Color = Color3.new(1, 1, 1)
local gradient = Gui.make("UIGradient", {
Rotation = if edge == "left" or edge == "right" then 90 else 0,
Transparency = NumberSequence.new(1),
}, stroke)
return { edge = edge, clip = clip, inner = inner, gradient = gradient }
end
local function fit(item, size, radius, thickness)
local t = thickness
local depth = math.max(radius, t + 1)
local clip, inner = item.clip, item.inner
if item.edge == "top" or item.edge == "bottom" then
local isTop = item.edge == "top"
clip.Position = if isTop then UDim2.new() else UDim2.new(0, 0, 1, -depth)
clip.Size = UDim2.new(1, 0, 0, depth)
inner.Position = UDim2.fromOffset(t, if isTop then t else depth - size.Y + t)
inner.Size = UDim2.new(1, -2 * t, 0, size.Y - 2 * t)
else
local isLeft = item.edge == "left"
clip.Position = if isLeft then UDim2.fromOffset(0, depth) else UDim2.new(1, -t - 1, 0, depth)
clip.Size = UDim2.new(0, t + 1, 1, -2 * depth)
inner.Position = UDim2.fromOffset(if isLeft then t else 2 * t + 1 - size.X, t - depth)
inner.Size = UDim2.fromOffset(size.X - 2 * t, size.Y - 2 * t)
end
end
function Outline.light(scope, parent, options)
local radius = options.radius
local thickness = options.thickness or Tokens.size.outline
local turn = options.turn or Tokens.time.comet
local root = Gui.frame(parent, { Name = "Light", Size = UDim2.fromScale(1, 1), ZIndex = LAYER })
local bands = {}
for _, edge in EDGES do
table.insert(bands, band(root, edge, radius, thickness))
end
local cache = {}
local look = { twin = options.twin == true, opacity = options.alpha or 1, tail = Color3.new(), head = Color3.new(), aspect = 1 }
local shown = -1
local function draw(step)
local entry = cache[step]
if not entry then
entry = {}
for i, item in bands do
entry[i] = Comet.strip(item.edge, step / STEPS, look) or false
end
cache[step] = entry
end
shown = step
for i, item in bands do
local strip = entry[i]
item.clip.Visible = strip ~= false
if strip then
item.gradient.Transparency = strip.transparency
item.gradient.Color = strip.color
end
end
end
local function reset()
table.clear(cache)
if shown >= 0 then
draw(shown)
end
end
local function resize()
local size = root.AbsoluteSize / Gui.scaleOf(root)
if size.X < 2 * radius or size.Y < 2 * radius then
return
end
for _, item in bands do
fit(item, size, radius, thickness)
end
local aspect = math.floor(size.X / size.Y * 200 + 0.5) / 200
if aspect ~= look.aspect then
look.aspect = aspect
reset()
end
end
Theme.paint(scope, function(palette)
look.tail, look.head = palette.rimTail, palette.rimHead
reset()
end)
Cleaner.add(scope, root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))
Cleaner.add(scope, root)
Shown.loop(scope, root, function(now)
local step = if Motion.isCalm() then RESTING_STEP else math.floor(now / turn % 1 * STEPS)
if step ~= shown then
draw(step)
end
end)
task.defer(resize)
return { frame = root }
end
return table.freeze(Outline)
end
modules["frontend/paint"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local SURFACES = { solid = true }
local Paint = {}
local function toneOf(palette, tone)
return (palette )[tone]
end
function Paint.fill(scope, instance, tone, alpha)
local strength = alpha or 1
instance.BackgroundTransparency = 1 - strength
local wasVeiled = false
Theme.paint(scope, function(palette)
instance.BackgroundColor3 = toneOf(palette, tone)
if SURFACES[tone] and (palette.isGlass or wasVeiled) then
wasVeiled = palette.isGlass
instance.BackgroundTransparency = 1 - strength * palette.veil
end
end)
end
function Paint.text(scope, instance, tone)
Theme.paint(scope, function(palette)
instance.TextColor3 = toneOf(palette, tone)
end)
end
function Paint.image(scope, instance, tone, alpha)
instance.ImageTransparency = 1 - (alpha or 1)
Theme.paint(scope, function(palette)
instance.ImageColor3 = toneOf(palette, tone)
end)
end
function Paint.edge(scope, parent, tone, alpha, thickness)
local stroke = Gui.stroke(parent, thickness)
stroke.Transparency = 1 - (alpha or Tokens.alpha.line)
Theme.paint(scope, function(palette)
stroke.Color = toneOf(palette, tone)
end)
return stroke
end
function Paint.driven(scope, initial, draw)
local tween = Motion.value(scope, initial, function(share)
draw(share, Theme.current())
end)
Theme.paint(scope, function(palette)
draw(tween.current, palette)
end)
return tween
end
return table.freeze(Paint)
end
modules["frontend/pair"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Columns = import("frontend/columns")
local View = import("frontend/view")
local LEAST = 220
local Pair = {}
function Pair.render(mount, control)
local holder = Gui.frame(mount.parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = mount.order })
local count = Columns.fit(mount.width, LEAST, 2, 0)
local items = {}
for i, child in { control.left, control.right } do
local item = Gui.stack(nil, 0)
mount.render(View.within(mount, item, nil, 0, mount.width / count), child)
items[i] = item
end
Columns.flow(mount.view.scope, holder, 2, LEAST, 0, items, nil, mount.width)
return holder
end
return table.freeze(Pair)
end
modules["frontend/palette"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Columns = import("frontend/columns")
local Surface = import("frontend/surface")
local View = import("frontend/view")
local COLUMNS = 2
local LEAST = 220
local Palette = {}
function Palette.render(mount, control)
local content = View.block(mount.view, mount.parent, mount.order)
local card = Surface.card(mount.view.scope, content)
local holder = Gui.frame(card.frame, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
local items = {}
for i, item in control.items do
local slot = Gui.stack(nil, 0)
mount.render(View.within(mount, slot, "card", i), item)
items[i] = slot
end
Columns.flow(mount.view.scope, holder, COLUMNS, LEAST, 0, items, nil, mount.width)
return content.Parent 
end
return table.freeze(Palette)
end
modules["frontend/panel"] = function(...)
local import = ...
local Signal = import("backend/signal")
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Circle = import("frontend/circle")
local Glass = import("frontend/glass")
local Kit = import("frontend/kit")
local Paint = import("frontend/paint")
local Presence = import("frontend/presence")
local Soft = import("frontend/soft")
local Text = import("frontend/text")
local Sheet = import("frontend/popups/sheet")
local Grip = import("frontend/window/grip")
local Placement = import("frontend/window/placement")
local HEAD = 40
local REBUILD_AFTER = 0.15
local WIDTH, HEIGHT = 320, 240
local LEAST = Vector2.new(160, 120)
local Panel = {}
function Panel.new(
scope,
context,
screen,
options,
menuShown
)
local own = Cleaner.new(scope)
local size = Vector2.new(options.width or WIDTH, options.height or HEIGHT)
local holder = Gui.frame(screen, { Name = options.id, Size = UDim2.fromOffset(size.X, size.Y), Visible = false })
local shadow = Soft.shadow(own, holder)
Glass.add(own, holder, Tokens.radius.panel)
local frame = Gui.frame(holder, { Size = UDim2.fromScale(1, 1), ZIndex = 1 })
Paint.fill(own, frame, "solid", 0.96)
Gui.corner(frame, Tokens.radius.panel)
Paint.edge(own, frame, "ink")
local bar = Gui.button(frame, { Size = UDim2.new(1, 0, 0, HEAD), Selectable = false })
Text.new(own, bar, options.title, Tokens.text.heading, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0) })
local area = Gui.frame(frame, { Position = UDim2.fromOffset(0, HEAD), Size = UDim2.new(1, 0, 1, -HEAD), ClipsDescendants = true })
Cleaner.add(own, holder)
local presence = Presence.new(own, holder, frame, shadow)
local placement = Placement.new(own, screen, holder, context.services.settings, function()
return size
end)
local isLocked = options.locked == true
local close = Circle.new(own, bar, "close", function()
presence.set(false)
end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -(HEAD - Circle.size) / 2, 0.5, 0) })
local function lock(locked)
isLocked = locked
close.Visible = not locked
end
lock(isLocked)
placement.follow(bar)
local mount = Sheet.mount(context, own, area, size.X, presence.isVisible)
local rebuild = Kit.build(mount, area, size.X, size.Y - HEAD, function(kit)
options.build(kit)
end)
local ticket = 0
local function resize(wanted)
size = wanted
holder.Size = UDim2.fromOffset(wanted.X, wanted.Y)
ticket += 1
local mine = ticket
task.delay(REBUILD_AFTER, function()
if mine == ticket and not own.closed then
rebuild()
end
end)
end
if options.resizable ~= false then
Grip.new(own, frame, {
size = function()
return size
end,
least = Vector2.new(options.minWidth or LEAST.X, options.minHeight or LEAST.Y),
resize = resize,
})
end
if not options.persistent then
Signal.connect(own, menuShown, function(isShown)
if not isShown then
presence.set(false)
end
end)
end
local function open()
placement.keep()
presence.set(true)
end
return {
open = open,
close = function()
presence.set(false)
end,
toggle = function()
if presence.isVisible() then
presence.set(false)
else
open()
end
end,
isOpen = presence.isVisible,
setSize = function(width, height)
resize(Vector2.new(width, height))
end,
setPosition = placement.move,
setLocked = lock,
}
end
return table.freeze(Panel)
end
modules["frontend/popups"] = function(...)
local import = ...
local Dialog = import("frontend/dialog")
local Settings = import("frontend/settings")
local Themes = import("frontend/themes")
local Kit = import("frontend/kit")
local View = import("frontend/view")
local Sheet = import("frontend/popups/sheet")
local INFO_WIDTH = 380
local CUSTOM_WIDTH, CUSTOM_HEIGHT = 420, 300
local Popups = {}
local function info(details)
return Dialog.popup({ title = details.title or "Info", lines = details.lines, confirm = "Close", width = details.width or INFO_WIDTH })
end
local function custom(context, definition, arg)
local width, height = definition.width or CUSTOM_WIDTH, definition.height or CUSTOM_HEIGHT
return {
width = width,
height = height,
isLocked = definition.locked,
build = function(scope, parent, size, close)
local mount = Sheet.mount(context, scope, parent, size.X)
if definition.title then
local head = Sheet.heading(scope, parent, Sheet.pad, View.read(definition.title))
View.text(mount.view, head, definition.title)
if not definition.locked then
Sheet.closer(scope, parent, close)
end
end
Kit.build(mount, parent, size.X, size.Y, function(kit)
definition.build(kit, arg)
end)
end,
}
end
function Popups.make(context, name, arg)
local definition = context.services.content.popups[name]
if definition then
return custom(context, definition, arg)
elseif name == "settings" then
return Settings.popup(context, if type(arg) == "string" then arg else nil)
elseif name == "themes" then
return Themes.popup(context)
elseif name == "info" then
return info(arg )
elseif name == "dialog" then
return Dialog.popup(arg )
end
return nil
end
return table.freeze(Popups)
end
modules["frontend/popups/sheet"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Circle = import("frontend/circle")
local Text = import("frontend/text")
local View = import("frontend/view")
local PAD = 18
local HEAD = 56

local Sheet = {}
Sheet.pad = PAD
Sheet.head = HEAD
local function always()
return true
end
function Sheet.mount(context, scope, parent, width, isShown)
local view = View.new(scope)
View.live(view, context.services, isShown or always)
return {
services = context.services,
host = context.host,
view = view,
parent = parent,
surface = "sheet",
order = 0,
width = width,
render = context.render,
}
end
function Sheet.heading(scope, parent, x, title, subtitle)
local holder = Gui.frame(parent, { Position = UDim2.fromOffset(x, 12), Size = UDim2.new(1, -x - 60, 0, HEAD - 12) })
Gui.column(holder, 0)
local head = Text.new(scope, holder, title, Tokens.text.sheetTitle, "ink", { LayoutOrder = 1 })
local note = Text.new(scope, holder, subtitle or "", Tokens.text.note, "faint", { LayoutOrder = 2 })
note.Visible = subtitle ~= nil
return head, note
end
function Sheet.closer(scope, parent, close)
Circle.new(scope, parent, "close", close, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -Circle.margin, 0, Circle.margin) })
end
return table.freeze(Sheet)
end
modules["frontend/presence"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local Tokens = import("shared/tokens")
local Reveal = import("frontend/reveal")
local OPEN, CLOSE = 0.55, 0.18
local OPEN_SCALE = 0.94
local PRIME_OPEN = 0.998

local Presence = {}
function Presence.new(scope, holder, content, shadow)
local runService = Env.service("RunService")
local reveal = Reveal.new(scope, holder, content, false, true)
local isVisible = false
local pending = nil
local share = Motion.value(scope, 0, function(value)
local clamped = math.clamp(value, 0, 1)
local shown = if not isVisible and clamped > PRIME_OPEN then PRIME_OPEN else clamped
reveal(shown, OPEN_SCALE + (1 - OPEN_SCALE) * value)
shadow.ImageTransparency = 1 - Tokens.alpha.shadow * clamped
end)
local function cancel()
local active = pending
if active then
pending = nil
active:Disconnect()
end
end
Cleaner.add(scope, cancel)
local function nextFrame(run)
cancel()
pending = runService.PreRender:Once(function()
pending = nil
if not scope.closed then
run()
end
end)
end
local function rest()
if not isVisible then
holder.Visible = false
end
end
return {
set = function(wanted)
if wanted == isVisible then
return false
end
isVisible = wanted
cancel()
if wanted then
holder.Visible = true
if share.current <= 0.001 and not Motion.isCalm() then
reveal(0, OPEN_SCALE)
nextFrame(function()
if isVisible then
Motion.to(share, 1, OPEN, "expoOut")
end
end)
else
Motion.to(share, 1, OPEN, "expoOut")
end
else
if share.current >= 0.999 and not Motion.isCalm() then
Motion.set(share, PRIME_OPEN)
nextFrame(function()
if not isVisible then
Motion.to(share, 0, CLOSE, "powerIn", nil, rest)
end
end)
else
Motion.to(share, 0, CLOSE, "powerIn", nil, rest)
end
end
return true
end,
isVisible = function()
return isVisible
end,
}
end
return table.freeze(Presence)
end
modules["frontend/presets"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Gui = import("shared/gui")
local Columns = import("frontend/columns")
local Segment = import("frontend/segment")
local Text = import("frontend/text")
local Tokens = import("shared/tokens")
local View = import("frontend/view")
local HEIGHT = 28
local TITLE, CUSTOM = "Preset", "Custom"
local Presets = {}
local function isMatching(mount, preset)
for flag, value in preset.values do
if Flags.get(mount.services.flags, flag) ~= value then
return false
end
end
return next(preset.values) ~= nil
end
function Presets.render(mount, control)
local view, scope = mount.view, mount.view.scope
local strip = Gui.frame(mount.parent, { Size = UDim2.new(1, 0, 0, HEIGHT), LayoutOrder = mount.order })
local title = Tokens.text.option
local lead = math.ceil(Text.width(TITLE, title)) + Tokens.space.loose
Text.new(scope, strip, TITLE, title, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, Tokens.space.tight, 0.5, 0) })
local labels = {}
for i, preset in control.presets do
labels[i] = preset.name
end
table.insert(labels, CUSTOM)
local segment = nil
local function matched()
for i, preset in control.presets do
if isMatching(mount, preset) then
return i
end
end
return 0
end
local function shown()
local index = matched()
return if index > 0 then index else #labels
end
local function apply(index)
local preset = control.presets[index]
if not preset then
if segment then
segment.select(shown())
end
return
end
for flag, value in preset.values do
Flags.set(mount.services.flags, flag, value)
end
mount.host.notify(`{preset.name} applied`)
View.refresh(view)
end
local function show()
if segment then
segment.select(shown())
end
end
Columns.watch(scope, strip, function(width)
if segment then
segment.resize(width - lead)
return
end
local made = Segment.new(scope, strip, { labels = labels, width = width - lead, onPick = apply })
made.root.Position = UDim2.fromOffset(lead, 0)
segment = made
show()
end)
View.watch(view, show)
view.footer = function()
local preset = control.presets[matched()]
return if preset then preset.text or "" else ""
end
return strip
end
return table.freeze(Presets)
end
modules["frontend/press"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local DEPTH = 0.95
local SHADE = 0.38
local TILT = 0.01
local RELEASE = 0.25
local Press = {}
function Press.back(button, radius)
local back = Gui.frame(button, { Name = "Back", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 0 })
Gui.corner(back, radius)
return back
end
function Press.fade(rest, sunk)
return rest + (1 - rest) * SHADE * sunk
end
function Press.driven(scope, button, back, draw)
local scale = if back then Gui.scale(back) else nil
local tween = Paint.driven(scope, 0, function(sunk, palette)
if back and scale then
scale.Scale = 1 - (1 - DEPTH) * sunk
back.Rotation = if sunk > 0 then TILT else 0
end
draw(sunk, palette)
end)
local held = nil
local function release()
local own = held
if own then
held = nil
Cleaner.destroy(own)
Motion.to(tween, 0, RELEASE, "sine")
end
end
Cleaner.add(scope, button.InputBegan:Connect(function(input)
if held or not button.Active or not Pointer.isPress(input) then
return
end
local own = Cleaner.new(scope)
held = own
Motion.to(tween, 1, Tokens.time.press, "ease")
Pointer.onRelease(own, input, release)
end))
Cleaner.add(scope, button.MouseLeave:Connect(release))
return tween
end
return table.freeze(Press)
end
modules["frontend/reveal"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Env = import("backend/env")
local Words = import("frontend/reveal/words")



local BLEED = 3
local TOLERANCE = 1.1
local SEEN = 0.5
local READY = 0.05
local Reveal = {}
local function walkVisible(root, keep)
local stack = root:GetChildren()
local top = #stack
while top > 0 do
local item = stack[top]
stack[top] = nil
top -= 1
if item:IsA("GuiObject") and not item.Visible then
continue
end
keep(item)
local children = item:GetChildren()
for i = 1, #children do
top += 1
stack[top] = children[i]
end
end
end
local function isVisibleUnder(item, root)
local current = item
while current and current ~= root do
if current:IsA("GuiObject") and not current.Visible then
return false
end
current = current.Parent
end
return current == root
end
function Reveal.new(scope, holder, content, isHeld, isDirect)
local lift = nil
local made = nil
local lastX = 0
local function follow(own, width, isWide)
local function match()
local unit = Gui.scaleOf(content)
local height = content.AbsoluteSize.Y / unit
local across = if isWide then content.AbsoluteSize.X / unit else width.Offset
if math.abs(height - holder.Size.Y.Offset) > TOLERANCE or (isWide and math.abs(across - holder.Size.X.Offset) > TOLERANCE) then
holder.Size = UDim2.new(if isWide then UDim.new(0, across) else width, UDim.new(0, height))
end
end
Cleaner.add(own, content:GetPropertyChangedSignal("AbsoluteSize"):Connect(match))
match()
end
local function group()
local existing = made
if existing then
return existing
end
local canvas = Gui.make("CanvasGroup", {
Name = "Reveal",
BackgroundTransparency = 1,
BorderSizePixel = 0,
AnchorPoint = Vector2.new(0.5, 0.5),
Position = UDim2.fromScale(0.5, 0.5),
Size = UDim2.new(1, BLEED * 2, 1, BLEED * 2),
GroupTransparency = 1,
})
local scale = Gui.scale(canvas)
scale.Name = Gui.passing
local inner = Gui.frame(canvas, { Position = UDim2.fromOffset(BLEED, BLEED), Size = UDim2.new(1, -BLEED * 2, 1, -BLEED * 2) })
local fresh = { group = canvas, scale = scale, inner = inner }
made = fresh
return fresh
end
local function safeParent(child, target)
if scope.closed then
return false
end
return pcall(function()
child.Parent = target
end)
end
local function keepTyping(move)
local box = Env.service("UserInputService"):GetFocusedTextBox()
if not box or not box:IsDescendantOf(content) then
move()
return
end
local cursor = box.CursorPosition
move()
task.defer(function()
if box.Parent and not box:IsFocused() then
box:CaptureFocus()
box.CursorPosition = cursor
end
end)
end
local function raise(opacity, scale, x)
local automatic, size = holder.AutomaticSize, holder.Size
local own = Cleaner.new(scope)
if automatic ~= Enum.AutomaticSize.None then
holder.AutomaticSize = Enum.AutomaticSize.None
follow(own, size.X, automatic == Enum.AutomaticSize.X or automatic == Enum.AutomaticSize.XY)
end
local parts = group()
parts.group.ZIndex = content.ZIndex
parts.group.GroupTransparency = 1 - opacity
parts.scale.Scale = scale
parts.group.Position = UDim2.new(0.5, x, 0.5, 0)
lastX = x
if not safeParent(parts.group, holder) then
Cleaner.destroy(own)
return
end
keepTyping(function()
safeParent(content, parts.inner)
end)
local words = Words.hold(scale)
lift = { own = own, automatic = automatic, size = size, words = words }
walkVisible(content, words.keep)
Cleaner.add(own, content.DescendantAdded:Connect(function(item)
task.defer(function()
if not own.closed and isVisibleUnder(item, content) then
words.keep(item)
end
end)
end))
end
local cover = nil
local wanted = nil
local function uncover()
local copy = cover
cover, wanted = nil, nil
if copy then
copy:Destroy()
end
end
local function settle()
local raised = lift
if not raised then
return
end
lift = nil
Cleaner.destroy(raised.own)
raised.words.release()
keepTyping(function()
safeParent(content, holder)
end)
local parts = made
if parts then
made = nil
parts.group:Destroy()
end
if raised.automatic ~= Enum.AutomaticSize.None then
holder.Size = raised.size
holder.AutomaticSize = raised.automatic
end
end
local function behind(move)
if scope.closed then
return
end
local copy = content:Clone()
copy.ZIndex = content.ZIndex + 1
if not safeParent(copy, holder) then
pcall(function()
copy:Destroy()
end)
return
end
cover = copy
task.delay(READY, function()
if cover ~= copy or scope.closed then
return
end
move()
task.delay(READY, function()
if cover == copy then
uncover()
end
end)
end)
end
Cleaner.add(scope, function()
local raised = lift
local parts = made
lift, made = nil, nil
if raised then
Cleaner.destroy(raised.own)
raised.words.release()
pcall(function()
if content.Parent ~= nil and holder.Parent ~= nil then
content.Parent = holder
end
end)
end
if parts then
parts.group:Destroy()
end
end)
return function(opacity, scale, offsetX)
local x = offsetX or 0
local isRest = not isHeld and opacity >= 0.999 and math.abs(scale - 1) < 0.0005 and math.abs(x) < 0.2
if not lift then
if isRest then
uncover()
elseif not isHeld and not isDirect and (cover or opacity > SEEN) and holder.Visible then
local isWaiting = wanted ~= nil
wanted = { opacity, scale, x }
if not isWaiting then
uncover()
wanted = { opacity, scale, x }
behind(function()
local latest = wanted 
wanted = nil
raise(latest[1], latest[2], latest[3])
end)
end
else
raise(opacity, scale, x)
end
return
end
if isRest then
local resting = made 
resting.group.GroupTransparency = 0
resting.scale.Scale = 1
resting.group.Position = UDim2.fromScale(0.5, 0.5)
lastX = 0
uncover()
settle()
return
end
uncover()
local parts = made 
parts.group.GroupTransparency = 1 - opacity
if parts.scale.Scale ~= scale then
parts.scale.Scale = scale
local raised = lift 
raised.words.scale(scale)
end
if math.abs(x - lastX) > 0.05 then
lastX = x
parts.group.Position = UDim2.new(0.5, x, 0.5, 0)
end
end
end
function Reveal.tween(scope, holder, content, fromScale, initial)
local show = Reveal.new(scope, holder, content)
return Motion.value(scope, initial, function(share)
show(math.clamp(share, 0, 1), fromScale + (1 - fromScale) * share)
end)
end
return table.freeze(Reveal)
end
modules["frontend/reveal/words"] = function(...)
local import = ...
local Gui = import("shared/gui")



local NUDGE = 1.0002
local held = (setmetatable({}, { __mode = "k" })) 
local function apply(entry)
local total = 1
for _, share in entry.shares do
total *= share
end
entry.counter.Scale = NUDGE / total
end
local Words = {}
function Words.hold(initial)
local own = {}
local current = initial
local self
self = table.freeze({
keep = function(item)
if not (item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox")) then
return
end
local words = item 
local isBlock = words.TextWrapped and (words.TextBounds.Y > words.TextSize * 1.5 or string.find(words.Text, "\n", 1, true) ~= nil)
if isBlock or words.TextScaled or own[words] or (words:IsA("TextButton") and words.Text == "") then
return
end
local entry = held[words]
if not entry then
if words:FindFirstChildOfClass("UIScale") or words:FindFirstChildWhichIsA("GuiObject") then
return
end
local counter = Gui.scale(words)
counter.Name = Gui.passing
entry = { counter = counter, shares = {} }
held[words] = entry
end
local found = entry 
own[words] = true
found.shares[self] = current
apply(found)
end,
scale = function(share)
current = share
for words in own do
local entry = held[words]
if entry then
entry.shares[self] = share
apply(entry)
end
end
end,
release = function()
for words in own do
local entry = held[words]
if entry then
entry.shares[self] = nil
if next(entry.shares) then
apply(entry)
else
held[words] = nil
entry.counter:Destroy()
end
end
end
table.clear(own)
end,
})
return self
end
return table.freeze(Words)
end
modules["frontend/roletag"] = function(...)
local import = ...
local Assets = import("backend/assets")
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Color = import("shared/color")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Outline = import("frontend/outline")
local Shown = import("frontend/shown")
local Text = import("frontend/text")
local SoftData = import("frontend/soft/softData")
local rgb = Color.rgb
local RIM = 2
local SIDE = 11
local BODY = 21
local OUTER_RADIUS = 9
local INNER_RADIUS = 7
local GLOW = 18
local MOTES = 14
local MOTE_LIFE = 3.2
local MOTE_STEP = 0.229
local MOTE_SPREAD = 0.85
local WAVE_LIFE = 2.4
local WAVE_STEP = 0.16
local SHEEN_SHARE = 0.55
local MAX_RANK = 4
local FLOW = { 0, 9, 6.5, 5, 3.8 }
local SHEEN = { 0, 0, 4.8, 4, 3.2 }
local ORB_ALPHA = { 0.45, 0.65, 0.85, 1, 1 }
local ORB_TURN = { 8, 6, 6, 6, 5 }
local HOLO = { rgb(169, 201, 255), rgb(255, 187, 236), rgb(255, 195, 160) }
local FIRST = rgb(226, 84, 136)
local SECOND = rgb(142, 28, 68)
local DUSK = rgb(20, 8, 14)
local PLAIN = rgb(29, 24, 26)
local SHADOW = rgb(28, 9, 16)
local INK = rgb(43, 17, 27)
local CREAM = rgb(255, 248, 240)
local WHITE = Color3.new(1, 1, 1)


local RoleTag = {}
local function linear(value)
return if value <= 0.04045 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
end
local function bright(color)
return 0.2126 * linear(color.R) + 0.7152 * linear(color.G) + 0.0722 * linear(color.B)
end
local function lookOf(role)
local isHolo = role.isHolo == true
local given = role.color
local first = if isHolo then HOLO[1] else given or FIRST
local second = if isHolo then HOLO[2] else role.color2 or (if given then first:Lerp(DUSK, 0.36) else SECOND)
local rank = math.clamp(math.floor(tonumber(role.rank) or MAX_RANK), 0, MAX_RANK)
if isHolo then
rank = math.max(rank, 2)
end
local isInk = isHolo or (rank > 0 and bright(first) > 0.3 and (role.color2 == nil or bright(second) > 0.3))
return { first = first, second = second, rank = rank, isInk = isInk }
end
local function wave(first, second, at)
local t = at % 1
return if t < 0.5 then first:Lerp(second, t * 2) else second:Lerp(first, (t - 0.5) * 2)
end
local function flowAt(first, second, phase)
local points = { ColorSequenceKeypoint.new(0, wave(first, second, phase)) }
for _, mark in { 0.5, 1, 1.5 } do
local at = mark - phase
if at > 0.01 and at < 0.99 then
table.insert(points, ColorSequenceKeypoint.new(at, wave(first, second, mark)))
end
end
table.insert(points, ColorSequenceKeypoint.new(1, wave(first, second, phase + 1)))
return ColorSequence.new(points)
end
local function layer(parent, color, z, isInset)
local inset = if isInset then RIM else 0
local frame = Gui.frame(parent, { Position = UDim2.fromOffset(inset, inset), Size = UDim2.new(1, -inset * 2, 1, -inset * 2), BackgroundTransparency = 0, BackgroundColor3 = color, ZIndex = z })
Gui.corner(frame, INNER_RADIUS)
return frame
end
local function glyphs(parent, name, look, isWave)
local style = Tokens.text.role
local color = if look.rank == 0 then look.first elseif look.isInk then INK else WHITE
local list = {}
local parts = if isWave then string.split(name, "") else { name }
local x = SIDE
for i, part in parts do
local label = Gui.make("TextLabel", {
BackgroundTransparency = 1,
AutomaticSize = Enum.AutomaticSize.XY,
Size = UDim2.new(),
AnchorPoint = Vector2.new(0, 0.5),
Position = UDim2.new(0, x, 0.5, 0),
Text = part,
TextColor3 = color,
TextStrokeColor3 = SHADOW,
TextStrokeTransparency = if look.rank > 0 and not look.isInk then 0.72 else 1,
ZIndex = 5,
})
Text.apply(label, style)
label.Parent = parent
if isWave then
x = SIDE + Text.width(string.sub(name, 1, i), style)
end
table.insert(list, label)
end
return list
end
local function motes(parent, look)
local list = {}
for i = 0, MOTES - 1 do
local isSmall = i % 2 == 1
local mote = Gui.frame(parent, { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, BackgroundColor3 = if isSmall then CREAM else look.first, ZIndex = 0 })
Gui.corner(mote, Tokens.radius.round)
table.insert(list, mote)
end
return list
end
local function drawMotes(list, now)
for i, mote in list do
local index = i - 1
local turn = index * 2.399
local x, y = math.cos(turn), math.sin(turn)
local life = ((now + index * MOTE_STEP) / MOTE_LIFE) % 1
local eased = 1 - (1 - life) ^ 2.2
local px = (x * 20 + x * 24 * eased) * MOTE_SPREAD
local py = (y * 10 + y * 15 * eased) * MOTE_SPREAD
local side = (if index % 2 == 1 then 2 else 3) * (0.4 + 0.6 * eased)
local alpha = if life < 0.3 then life / 0.3 else 1 - (life - 0.3) / 0.7
mote.Position = UDim2.new(0.5, math.floor(px + 0.5), 0.5, math.floor(py + 0.5))
mote.Size = UDim2.fromOffset(side, side)
mote.BackgroundTransparency = 1 - alpha
end
end
local function dress(content, look)
local rank = look.rank
if rank >= 3 then
Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = Assets.file(SoftData.dot),
ImageColor3 = look.first,
ImageTransparency = 0.8,
AnchorPoint = Vector2.new(0.5, 0.5),
Position = UDim2.fromScale(0.5, 0.5),
Size = UDim2.new(1, GLOW * 2, 1, GLOW * 2),
ZIndex = 0,
}, content)
end
local body = layer(content, if rank == 0 then look.first:Lerp(PLAIN, 0.87) else WHITE, 1, true)
body.Name = "Body"
if rank == 0 then
return nil, nil
end
local flow = Gui.make("UIGradient", { Color = flowAt(look.first, look.second, 0) }, body)
local gloss = layer(body, WHITE, 2, false)
Gui.make("UIGradient", {
Rotation = 90,
Color = ColorSequence.new(WHITE, Color3.new()),
Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 0.72) }),
}, gloss)
if rank < 2 then
return flow, nil
end
local band = layer(body, WHITE, 3, false)
local sheen = Gui.make("UIGradient", {
Rotation = 18,
Offset = Vector2.new(-1, 0),
Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 0.58), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1) }),
}, band)
return flow, sheen
end
local function build(scope, pill, role)
local look = lookOf(role)
local rank = look.rank
local width = Text.width(role.name, Tokens.text.role) + SIDE * 2 + RIM * 2
pill.Size = UDim2.fromOffset(math.ceil(width), BODY + RIM * 2)
local content = Cleaner.add(scope, Gui.frame(pill, { Size = UDim2.fromScale(1, 1) }))
Gui.corner(content, OUTER_RADIUS)
local rim = Gui.stroke(content)
rim.Color = look.first
rim.Transparency = if rank == 0 then 0.8 else 0.62
local flow, sheen = dress(content, look)
local body = (content:FindFirstChild("Body")) 
local isWave = rank >= MAX_RANK
local letters = glyphs(body, role.name, look, isWave)
local dots = if isWave then motes(content, look) else {}
if rank > 0 then
Outline.light(scope, content, { radius = OUTER_RADIUS, thickness = 1.5, twin = rank >= 3, turn = ORB_TURN[rank + 1], alpha = ORB_ALPHA[rank + 1] })
end
local flowTime, sheenTime = FLOW[rank + 1], SHEEN[rank + 1]
Shown.loop(scope, content, function(now)
local isCalm = Motion.isCalm()
if flow then
flow.Color = flowAt(look.first, look.second, if isCalm then 0 else now / flowTime % 1)
end
if sheen then
local share = now / sheenTime % 1 / SHEEN_SHARE
local eased = if share >= 1 then 1 else share * share * (3 - 2 * share)
sheen.Offset = Vector2.new(if isCalm then -1 else -0.8 + 1.6 * eased, 0)
end
if isWave then
for n, label in letters do
local lift = if isCalm then 0 else -0.2 + 1.1 * math.cos(2 * math.pi * (now + (n - 1) * WAVE_STEP) / WAVE_LIFE)
label.Position = UDim2.new(label.Position.X, UDim.new(0.5, math.floor(lift + 0.5)))
end
for _, dot in dots do
dot.Visible = not isCalm
end
if not isCalm then
drawMotes(dots, now)
end
end
end)
end
function RoleTag.new(scope, parent, props)
local pill = Gui.frame(parent, { Size = UDim2.fromOffset(0, BODY + RIM * 2), Visible = false })
for key, value in props or {} do
(pill )[key] = value
end
local own = nil
local shown = ""
return {
frame = pill,
set = function(role)
local key = if role then `{role.name}|{role.color}|{role.color2}|{role.rank}|{role.isHolo}` else ""
if key == shown then
return
end
shown = key
if own then
Cleaner.destroy(own)
own = nil
end
pill.Visible = role ~= nil
if role then
local fresh = Cleaner.new(scope)
own = fresh
build(fresh, pill, role)
end
end,
}
end
return table.freeze(RoleTag)
end
modules["frontend/row/gate"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Flags = import("backend/flags")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local View = import("frontend/view")
local COVER_LAYER = 6
local TONES = { page = "bg", card = "solid", sheet = "sheet", list = "bg" }
local guiService = Env.service("GuiService")
local holds = (setmetatable({}, { __mode = "k" })) 
local Gate = {}
function Gate.isOff(flags, control)
local gate = control.gate
if control.locked or (gate and Flags.get(flags, gate) ~= true) then
return true
end
local disabled = control.disabled
return disabled ~= nil and disabled()
end
function Gate.isBlocked(flags, control)
if Gate.isOff(flags, control) then
return true
end
local master = control.owner
if not master then
return false
end
return Gate.isOff(flags, master) or (master.flag ~= nil and Flags.get(flags, master.flag) ~= true)
end
function Gate.seal(scope, root)
local taken = {}
local isOn = false
local function take(item)
if not item:IsA("GuiObject") or taken[item] or not (item.Selectable or holds[item]) then
return
end
taken[item] = true
holds[item] = (holds[item] or 0) + 1
item.Selectable = false
if guiService.SelectedObject == item then
guiService.SelectedObject = nil
end
end
Cleaner.add(scope, root.DescendantAdded:Connect(function(item)
if isOn then
take(item)
end
end))
return function(isSealed)
if isSealed == isOn then
return
end
isOn = isSealed
if isSealed then
take(root)
for _, item in root:GetDescendants() do
take(item)
end
return
end
for item in taken do
holds[item] -= 1
if holds[item] == 0 then
holds[item] = nil
item.Selectable = true
end
end
table.clear(taken)
end
end
function Gate.apply(mount, root, control, radius)
if not control.locked and not control.gate and not control.disabled then
return
end
local cover = Gui.button(root, { Size = UDim2.fromScale(1, 1), ZIndex = COVER_LAYER, Active = true, Selectable = false, Visible = false })
Gui.corner(cover, radius or Tokens.radius.small)
Paint.fill(mount.view.scope, cover, TONES[mount.surface], 1 - Tokens.alpha.disabled)
local seal = Gate.seal(mount.view.scope, root)
View.watch(mount.view, function()
local isOff = Gate.isOff(mount.services.flags, control)
cover.Visible = isOff
seal(isOff)
end)
end
return table.freeze(Gate)
end
modules["frontend/row"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Hover = import("frontend/hover")
local Keybind = import("frontend/keybind")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local View = import("frontend/view")
local Gate = import("frontend/row/gate")
local PADDING = { page = 12, card = 12, sheet = 8, list = 4 }
local LOW = { page = 32, card = 32, sheet = 36, list = 36 }
local INSET = 5
local WORDS_LEAST = 130
local INFO_LABEL = "Info"


local Row = {}
local function column(parent)
local left = Gui.stack(parent, 1, { Size = UDim2.fromOffset(WORDS_LEAST, 0), LayoutOrder = 1 })
Gui.make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, left)
return left
end
local function words(mount, parent, control)
local view = mount.view
local title = Text.paragraph(view.scope, parent, "", Tokens.text.option, "ink", { LayoutOrder = 1 })
View.text(view, title, control.name)
local note = control.locked or control.text
if note then
local label = Text.paragraph(view.scope, parent, "", Tokens.text.detail, if control.locked then "pink" else "faint", { LayoutOrder = 2 })
View.text(view, label, note)
end
end
local function extras(mount, slot, control, bind)
local view = mount.view
local side = control.side
if side then
local action = Action.new(view.scope, slot, { label = "", height = 22, order = 1, width = side.width })
View.watch(view, function()
action.setLabel(View.read(side.label))
end)
action.root.Activated:Connect(side.onClick)
end
if control.info then
local button = Gui.button(slot, { Size = UDim2.fromOffset(0, Tokens.size.control - 10), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2 })
Gui.padding(button, 0, 6)
local label = Text.new(view.scope, button, INFO_LABEL, Tokens.text.tag, "faint", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
Hover.driven(view.scope, button, function(share, palette)
label.TextColor3 = palette.faint:Lerp(palette.pink, share)
end)
button.Activated:Connect(function()
mount.host.openPopup("info", control.info)
end)
end
if bind and not control.locked then
Keybind.option(mount, slot, bind, 3)
end
end
function Row.new(mount, control, options)
local view, surface = mount.view, mount.surface
local root = Gui.button(mount.parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = mount.order })
Paint.fill(view.scope, root, "ink", 0)
Gui.corner(root, Tokens.radius.small)
Hover.driven(view.scope, root, function(share)
root.BackgroundTransparency = 1 - Tokens.alpha.rowHover * share
end)
local body = Gui.frame(root, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
Gui.make("UISizeConstraint", { MinSize = Vector2.new(0, LOW[surface]) }, body)
if mount.order > 1 and surface ~= "card" then
local line = Gui.frame(root, { Size = UDim2.new(1, -PADDING[surface] * 2, 0, 1), Position = UDim2.fromOffset(PADDING[surface], 0) })
Paint.fill(view.scope, line, "ink", Tokens.alpha.line)
end
Gui.padding(body, INSET, PADDING[surface])
Gui.row(body, Tokens.space.gap).Wraps = true
if surface ~= "sheet" and surface ~= "list" then
table.insert(view.slides, body)
end
words(mount, column(body), control)
local slot = Gui.frame(body, { AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2 })
Gui.row(slot, Tokens.space.snug, Enum.HorizontalAlignment.Right)
extras(mount, slot, control, if options then options.bind else nil)
Gate.apply(mount, root, control)
return { root = root, slot = slot }
end
return table.freeze(Row)
end
end)()
end
do
(function()
modules["frontend/screen"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Gui = import("shared/gui")
local ORDER = 9000
local Screen = {}
local function mount(screen)
local hidden = Env.hiddenGui
if hidden then
local ok, found = pcall(hidden)
if ok and found and pcall(function()
screen.Parent = found
end) then
return
end
end
if pcall(function()
screen.Parent = Env.service("CoreGui")
end) then
return
end
local player = Env.service("Players").LocalPlayer
local gui = if player then player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5) else nil
if gui then
screen.Parent = gui
end
end
function Screen.new(scope, name)
local screen = Gui.make("ScreenGui", {
Name = name,
IgnoreGuiInset = true,
ResetOnSpawn = false,
DisplayOrder = ORDER,
ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
ScreenInsets = Enum.ScreenInsets.None,
})
mount(screen)
Cleaner.add(scope, screen)
return screen
end
return table.freeze(Screen)
end
modules["frontend/scroll"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Wheel = import("frontend/scroll/wheel")
local NOTCH = 70
local FOLLOW = 13
local SETTLED = 0.4
local BAR = 3
local BAR_SIDE, BAR_END = 3, 4
local HIT = 12
local SHORTEST = 24
local THUMB_ALPHA, THUMB_LIT = 0.45, 0.85
local FADE_HEIGHT = 22
local ARRIVE, DEPART = 0.5, 0.3
local LINGER = 1
local TRAVEL = 14


local isTouch = Env.service("UserInputService").TouchEnabled
local guiService = Env.service("GuiService")
local Scroll = {}
Scroll.block = Wheel.watch
Scroll.lane = BAR + BAR_SIDE * 2
function Scroll.centred(space)
return math.floor((space - BAR) / 2)
end
local function fadeOut(scope, holder, tone, edge)
local fade = Gui.frame(holder, { AnchorPoint = Vector2.new(0, edge), Position = UDim2.fromScale(0, edge), Size = UDim2.new(1, 0, 0, FADE_HEIGHT), ZIndex = 2 })
Paint.fill(scope, fade, tone)
Gui.corner(fade, Tokens.radius.normal)
Gui.make("UIGradient", { Rotation = if edge == 1 then 90 else 270, Transparency = NumberSequence.new(1, 0) }, fade)
return fade
end
local function ease(fade, left)
fade.Visible = left > 0.01
fade.BackgroundTransparency = 1 - math.clamp(left, 0, 1)
end
function Scroll.new(scope, parent, options)
local holder = Gui.frame(nil, { Size = UDim2.fromScale(1, 1) })
for key, value in options.props or {} do
(holder )[key] = value
end
local frame = Gui.make("ScrollingFrame", {
BackgroundTransparency = 1,
BorderSizePixel = 0,
Size = UDim2.fromScale(1, 1),
CanvasSize = UDim2.new(),
AutomaticCanvasSize = Enum.AutomaticSize.Y,
ScrollingDirection = Enum.ScrollingDirection.Y,
ScrollingEnabled = isTouch,
ScrollBarThickness = 0,
ScrollBarImageTransparency = 1,
ElasticBehavior = Enum.ElasticBehavior.Never,
}, holder)
local thumb = Gui.button(holder, { AnchorPoint = Vector2.new(1, 0), Visible = false, ZIndex = 3 })
local bar = Gui.frame(thumb, { AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0, BAR, 1, -BAR_END * 2) })
Paint.fill(scope, bar, "ink", THUMB_ALPHA)
Gui.corner(bar, Tokens.radius.round)
local side = options.side or BAR_SIDE
local lit, shown = 0, 0
local function draw()
bar.BackgroundTransparency = 1 - (THUMB_ALPHA + (THUMB_LIT - THUMB_ALPHA) * lit) * math.clamp(shown, 0, 1)
bar.Position = UDim2.new(1, -side + math.floor(TRAVEL * (1 - shown) + 0.5), 0, BAR_END)
end
Hover.driven(scope, thumb, function(share)
lit = share
draw()
end)
local presence = Motion.value(scope, 0, function(value)
shown = value
thumb.Visible = value > 0.01
draw()
end)
local isOver, ticket = false, 0
local function conceal()
Motion.to(presence, 0, DEPART, "powerInSoft")
end
local function reveal()
ticket += 1
local mine = ticket
if frame.AbsoluteCanvasSize.Y - frame.AbsoluteWindowSize.Y <= 0.5 then
conceal()
return
end
Motion.to(presence, 1, ARRIVE, "expoOut")
task.delay(LINGER, function()
if mine == ticket and not isOver and not scope.closed then
conceal()
end
end)
end
local above = if options.fade then fadeOut(scope, holder, options.fade, 0) else nil
local below = if options.fade then fadeOut(scope, holder, options.fade, 1) else nil
holder.Parent = parent
local function limit()
return math.max(frame.AbsoluteCanvasSize.Y - frame.AbsoluteWindowSize.Y, 0)
end
local glide = Motion.follow(scope, 0, FOLLOW, SETTLED, function(y)
frame.CanvasPosition = Vector2.new(0, y)
end)
local function redraw()
local maximum = limit()
local height = holder.AbsoluteSize.Y / Gui.scaleOf(holder)
if above and below then
local reach = FADE_HEIGHT * Gui.scaleOf(holder)
ease(above, math.min(frame.CanvasPosition.Y, maximum) / reach)
ease(below, (maximum - frame.CanvasPosition.Y) / reach)
end
if maximum > 0.5 then
local length = math.max(height * height / (height + maximum), SHORTEST)
thumb.Size = UDim2.fromOffset(HIT, length)
thumb.Position = UDim2.new(1, 0, 0, (height - length) * math.clamp(frame.CanvasPosition.Y / maximum, 0, 1))
end
end
local function scrollTo(y, isInstant)
local target = math.clamp(y, 0, limit())
if isInstant then
glide.set(target)
return
end
if not glide.isMoving() then
glide.set(frame.CanvasPosition.Y)
end
glide.to(target)
end
for _, property in { "CanvasPosition", "AbsoluteCanvasSize", "AbsoluteWindowSize" } do
Cleaner.add(scope, frame:GetPropertyChangedSignal(property):Connect(function()
redraw()
reveal()
end))
end
Hover.watch(scope, holder, function(over)
isOver = over
reveal()
end)
if not isTouch then
Wheel.watch(scope, frame, options.rank, function(notches)
local from = if glide.isMoving() then math.min(glide.target(), limit()) else frame.CanvasPosition.Y
scrollTo(from - notches * NOTCH)
end)
end
Cleaner.add(scope, guiService:GetPropertyChangedSignal("SelectedObject"):Connect(function()
local selected = guiService.SelectedObject
if not selected or not selected:IsA("GuiObject") or not selected:IsDescendantOf(frame) then
return
end
local viewTop = frame.AbsolutePosition.Y
local viewBottom = viewTop + frame.AbsoluteWindowSize.Y
local itemTop = selected.AbsolutePosition.Y
local itemBottom = itemTop + selected.AbsoluteSize.Y
local scale = Gui.scaleOf(holder)
if itemTop < viewTop + 12 then
scrollTo(frame.CanvasPosition.Y - (viewTop + 12 - itemTop) / scale)
elseif itemBottom > viewBottom - 12 then
scrollTo(frame.CanvasPosition.Y + (itemBottom - (viewBottom - 12)) / scale)
end
end))
Pointer.drag(scope, thumb, function(_start)
local from = frame.CanvasPosition.Y
return function(offset)
local track = holder.AbsoluteSize.Y / Gui.scaleOf(holder) - thumb.Size.Y.Offset
scrollTo(from + offset.Y / Gui.scaleOf(holder) * limit() / math.max(track, 1), true)
end, nil
end)
Cleaner.add(scope, holder)
return { holder = holder, frame = frame, scrollTo = scrollTo }
end
return table.freeze(Scroll)
end
modules["frontend/scroll/wheel"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Pointer = import("backend/pointer")
local Shown = import("frontend/shown")

local userInput = Env.service("UserInputService")
local areas = {}
local connection = nil
local Wheel = {}
local function isUnder(item, at)
local corner, size = item.AbsolutePosition, item.AbsoluteSize
return at.X >= corner.X and at.Y >= corner.Y and at.X <= corner.X + size.X and at.Y <= corner.Y + size.Y
end
local function dispatch(input)
if input.UserInputType ~= Enum.UserInputType.MouseWheel then
return
end
local best = nil
local at = Pointer.position()
for _, area in areas do
if (not best or area.rank >= best.rank) and Shown.is(area.frame) and isUnder(area.frame, at) then
best = area
end
end
if best and best.turn then
best.turn(input.Position.Z)
end
end
function Wheel.watch(scope, frame, rank, turn)
local area = { frame = frame, rank = rank, turn = turn }
table.insert(areas, area)
if not connection then
connection = userInput.InputChanged:Connect(dispatch)
end
Cleaner.add(scope, function()
local at = table.find(areas, area)
if at then
table.remove(areas, at)
end
if #areas == 0 and connection then
connection:Disconnect()
connection = nil
end
end)
end
return table.freeze(Wheel)
end
modules["frontend/search/branch"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local TRUNK_X = 24
local TICK = 12
local LINE = 2
local REST = 0.11
local LIT = 0.95
local DRAW = 0.4





local Branch = {}
function Branch.new(scope, holder)
local function piece()
local line = Gui.frame(holder, { BackgroundTransparency = 0, ZIndex = 3 })
local tween = nil
local made = Paint.driven(scope, 0, function(_share, palette)
local lit = if tween then tween.current else 0
line.BackgroundColor3 = palette.ink:Lerp(palette.pink, lit)
line.BackgroundTransparency = 1 - (REST + (LIT - REST) * lit)
end)
tween = made
return line, made
end
local upper, upperLit = piece()
local lower, lowerLit = piece()
local tick, tickLit = piece()
local isEnd = false
local drawn = nil
local function place()
local share = if drawn then drawn.current else 0
upper.Position = UDim2.fromOffset(TRUNK_X, 0)
upper.Size = UDim2.new(0, LINE, 0.5 * math.clamp(share * 2, 0, 1), 0)
lower.Position = UDim2.new(0, TRUNK_X, 0.5, 0)
lower.Size = UDim2.new(0, LINE, 0.5 * math.clamp(share * 2 - 1, 0, 1), 0)
lower.Visible = not isEnd
tick.Position = UDim2.new(0, TRUNK_X + LINE, 0.5, -LINE)
tick.Size = UDim2.fromOffset(math.floor(TICK * math.clamp(share * 2 - 1, 0, 1) + 0.5), LINE)
end
local progress = Motion.value(scope, 0, function(_share)
place()
end)
drawn = progress
local function to(tween, isLit)
Motion.to(tween, if isLit then 1 else 0, Tokens.time.fade, "ease")
end
return {
draw = function(wait)
Motion.to(progress, 1, DRAW, "ease", wait)
end,
shape = function(isLast)
isEnd = isLast
place()
end,
light = function(isAbove, isBelow, isOwn)
to(upperLit, isAbove)
to(lowerLit, isBelow)
to(tickLit, isOwn)
end,
}
end
return table.freeze(Branch)
end
modules["frontend/search/entry"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Reveal = import("frontend/reveal")
local View = import("frontend/view")
local Branch = import("frontend/search/branch")
local INDENT = 40
local SIDE = 6
local DROP = 10
local ENTER = 0.45
local MOVE = 0.45
local LEAVE = 0.14
local STAGGER = 0.05
local MOST_STAGGERED = 16






local Entry = {}
function Entry.new(mount, parent, isSub, build, resized, hovered)
local scope = Cleaner.new(mount.view.scope)
local holder = Gui.frame(parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = if isSub then 1 else 2 })
Cleaner.add(scope, holder)
local indent = if isSub then INDENT else 0
local content = Gui.stack(holder, 0)
local body = Gui.stack(content, 0)
Gui.padding(body, 0, SIDE, 0, SIDE + indent)
local child = View.within(mount, body, "card", 1, mount.width - indent - SIDE * 2)
child.view = View.nested(mount.view, scope)
build(child)
local branch = if isSub then Branch.new(scope, holder) else nil
Cleaner.add(scope, holder.MouseEnter:Connect(function()
hovered(true)
end))
Cleaner.add(scope, holder.MouseLeave:Connect(function()
hovered(false)
end))
local show = Reveal.new(scope, holder, content)
local fade = Motion.value(scope, 0, function(share)
show(math.clamp(share, 0, 1), 1)
end)
local y = Motion.value(scope, 0, function(at)
holder.Position = UDim2.fromOffset(0, math.floor(at + 0.5))
end)
local isPlaced = false
Cleaner.add(scope, content:GetPropertyChangedSignal("AbsoluteSize"):Connect(resized))
return {
branch = branch,
height = function()
return math.floor(content.AbsoluteSize.Y / Gui.scaleOf(content) + 0.5)
end,
place = function(at, order, hold)
holder.Interactable = true
if isPlaced then
Motion.to(y, at, MOVE, "expoOut")
Motion.to(fade, 1, LEAVE, "ease")
return false
end
isPlaced = true
local wait = hold + math.min(order, MOST_STAGGERED) * STAGGER
Motion.set(y, at - DROP)
Motion.to(y, at, ENTER, "glide", wait)
Motion.to(fade, 1, ENTER, "ease", wait)
if branch then
branch.draw(wait + Tokens.time.press)
end
return true
end,
leave = function(after)
holder.Interactable = false
Motion.to(fade, 0, LEAVE, "ease", nil, function()
Cleaner.destroy(scope)
after()
end)
end,
}
end
return table.freeze(Entry)
end
modules["frontend/search"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Finder = import("backend/search")
local Gui = import("shared/gui")
local Entry = import("frontend/search/entry")
local Wants = import("frontend/search/wants")
local Morph = import("frontend/search/morph")
local GAP = 16
local PADDING = 6
local APART = 10
local RESIZE = 0.45
local SETTLE = 0.05
local BUDGET = 0.004
local CLEAR = 0.12
local OPEN = 0.62
local CLOSE = 0.62
local JOIN = 0.14

local Search = {}
function Search.new(mount, source)
local base = mount.view.scope
local host = Gui.frame(mount.parent, { Size = UDim2.fromScale(1, 0), Visible = false })
local card = Gui.frame(host, { ClipsDescendants = true, ZIndex = 2 })
local sheet = Gui.frame(card, { Size = UDim2.fromScale(1, 1) })
local morph = Morph.new(base, host, source)
local live = {}
local wants = {}
local ticket = 0
local isQueued = false
local hold = 0
local overGroup = nil
local overIndex = 0
local function light()
for _, want in wants do
local entry = live[want.key]
local branch = if entry then entry.branch else nil
if branch then
local isSame = want.group == overGroup
local index = want.index or 0
branch.light(isSame and index <= overIndex, isSame and index < overIndex, isSame and index == overIndex)
end
end
end
local function hover(key, isOver)
for _, want in wants do
if want.key == key then
if isOver then
overGroup, overIndex = want.group, want.index or 0
elseif overGroup == want.group and overIndex == (want.index or 0) then
overGroup, overIndex = nil, 0
end
light()
return
end
end
end
local tall, open = 0, 0
local isOpen = false
local function draw()
if not host.Visible then
return
end
local width = host.AbsoluteSize.X / Gui.scaleOf(host)
local y, height, space = morph.draw(open, width, GAP, tall)
card.Position = UDim2.fromOffset(0, y)
card.Size = UDim2.fromOffset(math.floor(width + 0.5), height)
host.Size = UDim2.new(1, 0, 0, space)
end
local height = Motion.value(base, 0, function(value)
tall = value
draw()
end)
local spread = Motion.value(base, 0, function(value)
open = value
draw()
end)
local function rest()
if not isOpen then
host.Visible = false
morph.release()
source.cover(false)
end
end
local function inView(value)
local view = host:FindFirstAncestorOfClass("ScrollingFrame")
return if view then math.min(value, (view.AbsoluteSize.Y + view.CanvasPosition.Y) / Gui.scaleOf(view)) else value
end
local function resize(target)
Motion.set(height, inView(tall))
Motion.to(height, inView(target), RESIZE, "expoOut", nil, function()
Motion.set(height, target)
end)
end
local function unroll(target)
if #wants > 0 then
if isOpen then
resize(target)
return
end
isOpen = true
morph.take()
host.Visible = true
source.cover(true)
Motion.set(height, target)
Motion.to(spread, 1, OPEN, "flow")
elseif isOpen then
isOpen = false
morph.take()
Motion.set(height, inView(tall))
Motion.to(spread, 0, CLOSE, "recoil", nil, rest)
end
end
local function layout()
isQueued = false
if base.closed then
return
end
if not isOpen and #wants > 0 then
hold = math.max(hold, JOIN)
end
local y, entering = PADDING, 0
for i, want in wants do
local entry = live[want.key]
local tall = if entry then entry.height() else 0
if entry and tall > 0 then
if not want.isSub and y > PADDING then
y += APART
end
if entry.place(y, entering, hold) then
entering += 1
end
if entry.branch then
local nextWant = wants[i + 1]
entry.branch.shape(not (nextWant and nextWant.isSub))
end
y += tall
end
end
hold = 0
light()
unroll(y + PADDING)
end
local function arrange()
if not isQueued then
isQueued = true
task.defer(layout)
end
end
local function retire(kept)
local isLeaving = false
for key, entry in live do
if not kept[key] then
isLeaving = true
entry.leave(function()
live[key] = nil
arrange()
end)
end
end
return isLeaving
end
local function present(next, mine)
local started = os.clock()
local isBuilding = false
for _, want in next do
if not live[want.key] then
if os.clock() - started > BUDGET then
task.wait()
started = os.clock()
end
if mine ~= ticket or base.closed then
return
end
isBuilding = true
local key = want.key
live[key] = Entry.new(mount, sheet, want.isSub, want.build, arrange, function(isOver)
hover(key, isOver)
end)
end
end
if isBuilding then
task.wait()
task.wait()
if mine ~= ticket or base.closed then
return
end
end
local kept = {}
for _, want in next do
kept[want.key] = true
end
wants = next
hold = if retire(kept) then CLEAR else 0
arrange()
end
return {
reset = function()
ticket += 1
wants = {}
retire({})
arrange()
end,
run = function(query, only)
ticket += 1
local mine = ticket
task.delay(SETTLE, function()
if mine == ticket and not base.closed then
present(Wants.of(Finder.run(mount.services.schema, query, only), query), mine)
end
end)
end,
}
end
return table.freeze(Search)
end
modules["frontend/search/morph"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local OVERLAP = 16
local CONTENT_GONE = 2.6
local RING_FROM = 0.6







local Morph = {}
local function mix(from, to, share)
return from + (to - from) * share
end
function Morph.new(scope, parent, source)
local count = #source.cards
local backs = Gui.make("CanvasGroup", { BackgroundTransparency = 1, GroupTransparency = 1 - Tokens.alpha.glass, Size = UDim2.fromScale(1, 1), ZIndex = 0 }, parent)
local faces = Gui.make("CanvasGroup", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Interactable = false }, parent)
local ring = Gui.frame(parent, { ZIndex = 3 })
Gui.corner(ring, Tokens.radius.large)
local line = Paint.edge(scope, ring, "ink")
local parts = {}
for i = 1, count do
local back = Gui.frame(backs, {})
Paint.fill(scope, back, "solid")
Gui.corner(back, Tokens.radius.large)
local outline = Gui.frame(parent, { ZIndex = 1 })
Gui.corner(outline, Tokens.radius.large)
parts[i] = { back = back, edge = Paint.edge(scope, outline, "ink"), face = nil }
end
local restY, restWidth, restHeight, restArea = 0, 0, 0, 0
local titleY, titleHeight = 0, 0
local title = nil
local function clear()
local shown = title
if shown then
shown:Destroy()
title = nil
end
for _, part in parts do
local face = part.face
if face then
face:Destroy()
part.face = nil
end
end
end
return {
take = function()
local first = source.cards[1]
if source.area.AbsoluteSize.Y > 1 and first.AbsoluteSize.X > 0 then
local unit = Gui.scaleOf(first)
restY = (first.AbsolutePosition.Y - source.area.AbsolutePosition.Y) / unit
restWidth, restHeight = first.AbsoluteSize.X / unit, first.AbsoluteSize.Y / unit
restArea = source.area.AbsoluteSize.Y / unit
titleY = (source.title.AbsolutePosition.Y - source.area.AbsolutePosition.Y) / unit
titleHeight = source.title.AbsoluteSize.Y / unit
end
clear()
local copy = source.title:Clone()
copy.Position = UDim2.fromOffset(0, titleY)
copy.Size = UDim2.new(1, 0, 0, math.floor(titleHeight + 0.5))
copy.AutomaticSize = Enum.AutomaticSize.None
copy.Parent = faces
title = copy
for i, card in source.cards do
local face = card:Clone()
face.BackgroundTransparency = 1
for _, child in face:GetChildren() do
if child:IsA("UIStroke") then
child:Destroy()
end
end
face.Parent = faces
parts[i].face = face
end
end,
draw = function(progress, width, top, tall)
local share = math.clamp(progress, 0, 1)
local y = math.floor(mix(restY, top, progress) + 0.5)
local height = math.max(math.floor(mix(restHeight, tall, progress) + 0.5), 0)
local gap = (width - restWidth * count) / math.max(count - 1, 1)
local slice = width / count
for i, part in parts do
local left = if i > 1 then OVERLAP else 0
local right = if i < count then OVERLAP else 0
local x = math.floor(mix((i - 1) * (restWidth + gap), (i - 1) * slice - left, progress) + 0.5)
local wide = math.floor(mix(restWidth, slice + left + right, progress) + 0.5)
part.back.Position = UDim2.fromOffset(x, y)
part.back.Size = UDim2.fromOffset(wide, height)
local outline = part.edge.Parent 
outline.Position = part.back.Position
outline.Size = part.back.Size
part.edge.Transparency = 1 - Tokens.alpha.line * math.clamp(1 - share * 3, 0, 1)
local face = part.face
if face then
face.Position = UDim2.fromOffset(x, y)
face.Size = UDim2.fromOffset(math.floor(restWidth + 0.5), math.floor(restHeight + 0.5))
end
end
faces.GroupTransparency = math.clamp(share * CONTENT_GONE, 0, 1)
faces.Visible = faces.GroupTransparency < 1
ring.Position = UDim2.fromOffset(0, y)
ring.Size = UDim2.fromOffset(math.floor(width + 0.5), height)
line.Transparency = 1 - Tokens.alpha.line * math.clamp((share - RING_FROM) / (1 - RING_FROM), 0, 1)
return y, height, math.floor(mix(restArea, top + tall, share) + 0.5)
end,
release = clear,
}
end
return table.freeze(Morph)
end
modules["frontend/search/wants"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Text = import("frontend/text")
local View = import("frontend/view")
local NONE_TOP = 24
local NONE_HEIGHT = 84

local Wants = {}
local asked = ""
local function noneOf(query)
asked = query
return {
key = "none",
isSub = false,
build = function(mount)
local scope = mount.view.scope
local box = Gui.stack(mount.parent, Tokens.space.hair, { Size = UDim2.new(1, 0, 0, NONE_HEIGHT), AutomaticSize = Enum.AutomaticSize.None })
Gui.padding(box, NONE_TOP, 0, 0, 0)
Text.paragraph(scope, box, "No Results", Tokens.text.label, "ink", { LayoutOrder = 1, TextXAlignment = Enum.TextXAlignment.Center })
local line = Text.paragraph(scope, box, "", Tokens.text.body, "dim", { LayoutOrder = 2, TextXAlignment = Enum.TextXAlignment.Center })
View.text(mount.view, line, function()
return `Nothing matches "{asked}"`
end)
end,
}
end
function Wants.of(hits, query)
if #hits == 0 then
return { noneOf(query) }
end
local wants = {}
local group, index = "", 0
for i, hit in hits do
local key = `{hit.page.name}/{hit.section.title}/{hit.isSub}/{tostring(hit.control)}`
local nextHit = hits[i + 1]
if hit.isSub then
index += 1
else
group, index = if nextHit and nextHit.isSub then key else "", 0
end
table.insert(wants, {
key = key,
group = if group == "" then nil else group,
index = index,
isSub = hit.isSub,
build = function(mount)
mount.render(mount, hit.control)
end,
})
end
return wants
end
return table.freeze(Wants)
end
modules["frontend/searchbox"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Dropdown = import("frontend/dropdown")
local Paint = import("frontend/paint")
local Shown = import("frontend/shown")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local Tools = import("frontend/searchbox/tools")
local HEIGHT = 92
local SIDE = 16
local TOP = 10
local FIELD = 30
local FOCUS_TRIES = 90
local TOOLS = 34
local TOOLS_GAP = 6
local SCOPE = 112
local ALL = "All pages"
local HINT = "Search features, settings and pages"






local Searchbox = {}
local function pages(mount)
local labels = { ALL }
for _, page in mount.services.schema.pages do
if not page.isHome then
table.insert(labels, page.label)
end
end
return labels
end
function Searchbox.new(mount, options)
local scope = mount.view.scope
local card = Surface.card(scope, mount.parent, { Size = UDim2.new(1, 0, 0, HEIGHT), AutomaticSize = Enum.AutomaticSize.None, LayoutOrder = options.order })
local frame = card.frame
local input = Gui.make("TextBox", {
BackgroundTransparency = 1,
Position = UDim2.fromOffset(SIDE, TOP),
Size = UDim2.new(1, -SIDE * 2, 0, FIELD),
ClearTextOnFocus = false,
PlaceholderText = HINT,
Text = "",
TextXAlignment = Enum.TextXAlignment.Left,
ClipsDescendants = true,
}, frame)
Text.apply(input, Tokens.text.label)
Paint.text(scope, input, "ink")
local ring = Paint.driven(scope, 0, function(share, palette)
input.PlaceholderColor3 = palette.faint
card.stroke.Color = palette.ink:Lerp(palette.pink, share)
card.stroke.Transparency = 1 - (Tokens.alpha.line + (Tokens.alpha.hoverOutline - Tokens.alpha.line) * share)
end)
local tools = Gui.frame(frame, { Position = UDim2.fromOffset(SIDE - 4, TOP + FIELD + TOOLS_GAP), Size = UDim2.new(1, -SIDE * 2 + 8, 0, TOOLS) })
local page = nil
local function changed()
options.onQuery(input.Text, page)
end
local send = Tools.new(mount, tools, function()
if input.Text == "" then
input:CaptureFocus()
else
changed()
end
end)
local holder = Gui.frame(tools, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -Tools.send - Tokens.space.gap, 0.5, 0), Size = UDim2.fromOffset(SCOPE, Tokens.size.control) })
Dropdown.new(mount, holder, {
width = SCOPE,
isFlat = true,
values = function()
return pages(mount)
end,
read = function()
return page or ALL
end,
pick = function(value)
page = if value == ALL then nil else value
changed()
end,
})
input:GetPropertyChangedSignal("Text"):Connect(function()
send(input.Text ~= "")
changed()
end)
input.Focused:Connect(function()
Motion.to(ring, 1, Tokens.time.hover, "expoOut")
if options.onOpen then
options.onOpen()
end
end)
input.FocusLost:Connect(function()
Motion.to(ring, 0, Tokens.time.hover, "css")
end)
return {
focus = function()
task.spawn(function()
for _ = 1, FOCUS_TRIES do
if input.Parent == nil then
return
end
if Shown.is(input) then
input:CaptureFocus()
return
end
task.wait()
end
end)
end,
set = function(query, only)
page = only
if input.Text == query then
changed()
else
input.Text = query
end
end,
}
end
return table.freeze(Searchbox)
end
modules["frontend/searchbox/tools"] = function(...)
local import = ...
local Config = import("backend/config")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Circle = import("frontend/circle")
local Hover = import("frontend/hover")
local Press = import("frontend/press")
local Icons = import("frontend/icons")
local Paint = import("frontend/paint")
local SEND = 34
local ICON = 17
local Tools = {}
Tools.send = SEND
local function quickSave(mount)
local services = mount.services
local values = services.settings.values
local name = values.selectedConfig
if name == "None" or name == "" then
name = if values.configName ~= "" then values.configName else "Quick Save"
end
return Config.save(services.config, name, services.flags, services.settings)
end
local function sendButton(mount, parent, onClick)
local scope = mount.view.scope
local button = Gui.button(parent, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(SEND, SEND) })
local back = Press.back(button, Tokens.radius.normal)
local icon = Icons.new(scope, button, "search", "dim", ICON, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
local hover = nil
local ready = nil
local function draw(_share, palette)
local over = if hover then hover.current else 0
local on = if ready then ready.current else 0
local ghost = Tokens.alpha.ghost + (Tokens.alpha.ghostHover - Tokens.alpha.ghost) * over
local light = if palette.ink.R > 0.5 then palette.ink else palette.onInk
back.BackgroundColor3 = palette.ink:Lerp(palette.wing, on)
back.BackgroundTransparency = 1 - (ghost + (1 - ghost) * on)
icon.ImageColor3 = palette.dim:Lerp(light, on)
end
hover = Hover.driven(scope, button, draw)
ready = Paint.driven(scope, 0, draw)
Press.driven(scope, button, back, function(sunk)
icon.ImageTransparency = Press.fade(0, sunk)
end)
button.Activated:Connect(onClick)
return function(isReady)
Motion.to(ready , if isReady then 1 else 0, Tokens.time.hover, "css")
end
end
function Tools.new(mount, parent, onSend)
local scope = mount.view.scope
local services = mount.services
local shortcuts = {
{
icon = "keyboard",
run = function()
mount.host.openPopup("settings", "General")
end,
},
{
icon = "save",
run = function()
mount.host.notify(quickSave(mount))
end,
},
{
icon = "copy",
run = function()
mount.host.notify(Config.copyCode(services.config, services.flags, services.settings))
end,
},
}
local left = Gui.frame(parent, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(0, Circle.flatSize), AutomaticSize = Enum.AutomaticSize.X })
Gui.row(left, Tokens.space.tight)
for i, shortcut in shortcuts do
Circle.flat(scope, left, shortcut.icon, shortcut.run, { LayoutOrder = i })
end
return sendButton(mount, parent, onSend)
end
return table.freeze(Tools)
end
modules["frontend/segment"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local PADDING = 3
local SIDE = 11
local HEIGHT = 28
local APPEAR = 0.3


local Segment = {}
function Segment.width(labels)
local total = PADDING * 2
for _, value in labels do
total += math.ceil(Text.width(value, Tokens.text.button)) + SIDE * 2
end
return total
end
function Segment.new(scope, parent, options)
local labels = options.labels
local natural = {}
local total = 0
for i, value in labels do
natural[i] = math.ceil(Text.width(value, Tokens.text.button)) + SIDE * 2
total += natural[i]
end
local fit = if options.width then (options.width - PADDING * 2) / total else 1
local widths = {}
for i, width in natural do
widths[i] = width * fit
end
local root = Gui.frame(parent, { Size = UDim2.fromOffset(total * fit + PADDING * 2, HEIGHT), LayoutOrder = options.order or 0 })
Paint.fill(scope, root, "ink", Tokens.alpha.field)
Gui.corner(root, Tokens.radius.normal)
local thumb = Gui.frame(root, { Size = UDim2.fromOffset(0, HEIGHT - PADDING * 2) })
Paint.fill(scope, thumb, "ink", Tokens.alpha.thumb)
Gui.corner(thumb, Tokens.radius.small)
local presence = Motion.value(scope, 0, function(share)
thumb.BackgroundTransparency = 1 - Tokens.alpha.thumb * share
end)
local isFresh = true
local offset = 0
local starts = {}
local texts = {}
local picked = 0
local select
local function colour(i, palette)
texts[i].TextColor3 = if i == picked then palette.ink else palette.dim
end
local place = Motion.value(scope, 0, function(at)
local lower = math.clamp(math.floor(at), 1, math.max(#labels, 1))
local upper = math.min(lower + 1, #labels)
local share = math.clamp(at, 1, math.max(#labels, 1)) - lower
if starts[lower] then
thumb.Position = UDim2.fromOffset(starts[lower] + (starts[upper] - starts[lower]) * share, PADDING)
thumb.Size = UDim2.fromOffset(widths[lower] + (widths[upper] - widths[lower]) * share, HEIGHT - PADDING * 2)
end
end)
for i, value in labels do
local button = Gui.button(root, { Position = UDim2.fromOffset(PADDING + offset, 0), Size = UDim2.fromOffset(widths[i], HEIGHT), Text = value })
Text.apply(button, Tokens.text.button)
starts[i] = PADDING + offset
texts[i] = button
offset += widths[i]
Hover.watch(scope, button, function(isOver)
local palette = Theme.current()
button.TextColor3 = if isOver or i == picked then palette.ink else palette.dim
end)
button.Activated:Connect(function()
if i == picked then
return
end
select(i)
options.onPick(i)
end)
end
Theme.paint(scope, function(palette)
for i in texts do
colour(i, palette)
end
end)
function select(index)
local isOpening = isFresh
isFresh = false
if index == picked then
return
end
local wasEmpty = starts[picked] == nil
picked = index
for i in texts do
colour(i, Theme.current())
end
if starts[index] == nil then
Motion.to(presence, 0, APPEAR, "ease")
return
end
if wasEmpty then
Motion.set(place, index)
else
Motion.to(place, index, Tokens.time.thumb, "expoOut")
end
if isOpening then
Motion.set(presence, 1)
else
Motion.to(presence, 1, APPEAR, "ease")
end
end
local function resize(width)
local share = (width - PADDING * 2) / total
local at = PADDING
for i, button in texts do
widths[i] = natural[i] * share
starts[i] = at
button.Position = UDim2.fromOffset(at, 0)
button.Size = UDim2.fromOffset(widths[i], HEIGHT)
at += widths[i]
end
root.Size = UDim2.fromOffset(width, HEIGHT)
place.apply(place.current)
end
return { root = root, select = select, resize = resize }
end
return table.freeze(Segment)
end
modules["frontend/settings/bridge"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Settings = import("backend/settings")
local Signal = import("backend/signal")
local Bridge = {}
function Bridge.new(scope, settings, keys)
local flags = Flags.new()
for _, key in keys do
Flags.define(flags, key, settings.values[key], false, function(value)
Settings.set(settings, key, value)
end)
end
Signal.connect(scope, settings.changed, function(key)
if flags.definitions[key] then
Flags.assign(flags, key, settings.values[key])
end
end)
return flags
end
return table.freeze(Bridge)
end
modules["frontend/settings/config"] = function(...)
local import = ...
local Config = import("backend/config")
local Settings = import("backend/settings")
local Action = import("frontend/action")
local Dialog = import("frontend/dialog")
local Dropdown = import("frontend/dropdown")
local Field = import("frontend/field")
local Row = import("frontend/row")
local Segment = import("frontend/segment")
local View = import("frontend/view")
local FIELD = 170
local MENU = 140
local SCOPES = { "All Games", "This Game" }
local ConfigPage = {}
local function row(mount, order, name, text)
return Row.new(View.within(mount, mount.parent, nil, order), { kind = "label", name = name, text = text })
end
local function press(mount, parent, label, order, run)
local action = Action.new(mount.view.scope, parent, { label = label, order = order })
action.root.Activated:Connect(function()
run()
View.refresh(mount.view)
end)
end
function ConfigPage.parts(services, host)
local settings, store, flags = services.settings, services.config, services.flags
local function names()
return Config.list(store)
end
local function selected()
return settings.values.selectedConfig
end
local function configs(mount)
local make = row(mount, 1, "New Config", "Save your setup")
local field = Field.new(mount.view.scope, make.slot, {
width = FIELD,
placeholder = "Type a name",
maxLength = 32,
order = 1,
onCommit = function(typed)
Settings.set(settings, "configName", typed)
return true
end,
})
press(mount, make.slot, "Save", 2, function()
host.notify(Config.save(store, field.box.Text, flags, settings))
field.show("")
Settings.set(settings, "configName", "")
end)
local saved = row(mount, 2, "Saved", "Load or delete one")
Dropdown.new(mount, saved.slot, {
values = names,
read = selected,
order = 1,
width = MENU,
pick = function(value)
Settings.set(settings, "selectedConfig", value)
end,
})
press(mount, saved.slot, "Load", 2, function()
host.notify(Config.load(store, selected(), flags, settings))
end)
press(mount, saved.slot, "Delete", 3, function()
local name = selected()
host.openPopup("dialog", Dialog.question({ "Are you sure you want to delete", `'{name}'?` }, function()
host.notify(Config.delete(store, name))
Settings.set(settings, "selectedConfig", "None")
end))
end)
local start = row(mount, 3, "Load On Start", "Autoload selected config when executed")
Dropdown.new(mount, start.slot, {
values = names,
read = function()
return Config.defaultName(store) or "None"
end,
order = 1,
width = MENU,
pick = function(value)
Config.setDefault(store, value, settings.values.defaultScope)
end,
})
local scope = row(mount, 4, "Use It For", "Where it loads")
local segment = Segment.new(mount.view.scope, scope.slot, {
labels = SCOPES,
order = 1,
onPick = function(index)
Settings.set(settings, "defaultScope", SCOPES[index])
Config.setDefault(store, Config.defaultName(store) or "None", SCOPES[index])
end,
})
View.watch(mount.view, function()
segment.select(table.find(SCOPES, settings.values.defaultScope) or 0)
end)
local share = row(mount, 5, "Import and Export", "Import or Export a configuration")
press(mount, share.slot, "Copy", 1, function()
host.notify(Config.copyCode(store, flags, settings))
end)
press(mount, share.slot, "Import", 2, function()
host.notify(Config.importCode(store, flags, settings, nil))
end)
end
return { { title = "Configs", fill = configs } }
end
return table.freeze(ConfigPage)
end
modules["frontend/settings/customization"] = function(...)
local import = ...
local Theme = import("backend/theme")
local Settings = import("backend/settings")
local Dialog = import("frontend/dialog")
local Sections = import("frontend/settings/sections")
local Customization = {}
function Customization.parts(services, host)
local settings = services.settings
local function isOpacityOff()
return settings.values.lowEnd or Theme.find(settings.values.theme).isGlass
end
local controls = {
{
kind = "button",
name = "Theme",
text = "The look of the entire UI",
label = function()
return settings.values.theme
end,
onClick = function()
host.openPopup("themes", nil)
end,
},
{ kind = "toggle", name = "Animated Theme", text = "Moving colors behind the menu, off keeps them still", flag = "isAnimated", bindable = false, disabled = function()
return settings.values.lowEnd or Theme.find(settings.values.theme).isGlass
end },
{ kind = "slider", name = "Menu Size", text = "The scale of the UI", flag = "scale", min = Settings.LIMITS.scale.min, max = Settings.LIMITS.scale.max, float = true },
{ kind = "toggle", name = "UI Opacity", text = "The opacity of the UI", flag = "isSeeThrough", bindable = false, disabled = isOpacityOff },
{
kind = "slider",
name = "UI Opacity Amount",
text = "The amount for opacity",
flag = "opacity",
min = Settings.LIMITS.opacity.min,
max = Settings.LIMITS.opacity.max,
float = true,
disabled = function()
return isOpacityOff() or not settings.values.isSeeThrough
end,
},
{ kind = "toggle", name = "Less Motion", text = "Minimal amount of animations are used", flag = "lessMotion", bindable = false },
{ kind = "toggle", name = "Background Blur", text = "Softly blurs the game behind the menu", flag = "blur", bindable = false, disabled = function()
return settings.values.lowEnd
end },
{
kind = "button",
name = "Low End Mode",
text = "No animations and fewer visual features for weak devices",
label = function()
return if settings.values.lowEnd then "Turn off" else "Turn on"
end,
onClick = function()
if settings.values.lowEnd then
Settings.set(settings, "lowEnd", false)
else
host.openPopup("dialog", Dialog.performance(function()
Settings.set(settings, "lowEnd", true)
end))
end
end,
},
{
kind = "button",
name = "Reset to Defaults",
text = "This will reset colors, size and all visuals back to default",
label = "Reset",
onClick = function()
Settings.resetLook(settings)
end,
},
}
return { { title = "Look", fill = Sections.rows(controls) } }
end
return table.freeze(Customization)
end
modules["frontend/settings/general"] = function(...)
local import = ...
local Binds = import("backend/binds")
local Keys = import("backend/keys")
local Settings = import("backend/settings")
local Keybinds = import("frontend/settings/keybinds")
local Sections = import("frontend/settings/sections")
local MENU = "menu"
local General = {}
local function toggle(name, text, flag)
return { kind = "toggle", name = name, text = text, flag = flag, bindable = false }
end
function General.parts(services, host)
local settings = services.settings
local menu = {
{
kind = "button",
name = "Menu Keybind",
text = "Keybind to show or hide the UI",
label = function()
local capture = services.binds.capture
return if capture and capture.id == MENU then "Press a key" else Keys.short(settings.values.keybind)
end,
onClick = function()
Binds.capture(services.binds, MENU, function(key)
if key and key ~= "" then
Settings.set(settings, "keybind", key)
end
end)
end,
},
toggle("Notifications", "Shows a notification when settings are changed", "notifications"),
{
kind = "corner",
name = "Notification Layout",
text = "Preferred Notification Layout/Position.",
flag = "notifyCorner",
onChange = function(_value)
host.notify("Notification Layout", "Notifications show up here")
end,
},
toggle("Watermark", "Shows a watermark with useful info top left", "watermark"),
{ kind = "corner", name = "Watermark Position", text = "Preferred Watermark Position.", flag = "watermarkCorner" },
{ kind = "button", name = "Menu Place", text = "Put the menu back in the middle", label = "Reset", onClick = host.recenter },
}
local startUp = {
toggle("Start Hidden", "When executed the UI is automatically hidden", "startHidden"),
toggle("Hide Loader on Start", "Hides the loading card when the script starts", "hideLoader"),
toggle("Auto Load on Redirections", "The script will auto load when server hop or changed game", "autoReload"),
}
return {
{ title = "Menu", fill = Sections.rows(menu) },
{ title = "Start Up", fill = Sections.rows(startUp) },
{ title = "Keybinds", fill = function(mount)
Keybinds.fill(mount)
end },
}
end
return table.freeze(General)
end
modules["frontend/settings"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Circle = import("frontend/circle")
local Links = import("frontend/links")
local Stage = import("frontend/stage")
local Text = import("frontend/text")
local Bridge = import("frontend/settings/bridge")
local Config = import("frontend/settings/config")
local Customization = import("frontend/settings/customization")
local General = import("frontend/settings/general")
local Player = import("frontend/settings/player")
local Sections = import("frontend/settings/sections")
local Updates = import("frontend/settings/updates")
local WIDTH, HEIGHT = 660, 408
local MARGIN = Circle.margin
local TABS_Y = MARGIN - 2
local ROW_PADDING = 4
local TABS_HEIGHT = 30
local CONTENT_X, CONTENT_Y, CONTENT_BOTTOM = 4, 50, 6
local GUTTER = MARGIN - CONTENT_X - ROW_PADDING
local BAR_SIDE = 2
local SIDE_HEIGHT = Circle.size
local KEYS = { "scale", "isSeeThrough", "opacity", "lessMotion", "blur", "lowEnd", "notifications", "notifyCorner", "watermark", "watermarkCorner", "startHidden", "hideLoader", "autoReload", "isAnimated", "antiAfk", "hideName", "hideStyle", "hideEveryone", "hideRemove", "hideText" }
local NAMES = { "Customization", "General", "Player", "Config", "Updates" }
local Settings = {}
local function corner(scope, parent, services, host, close)
local options = services.options
local right = Gui.frame(parent, {
AnchorPoint = Vector2.new(1, 0),
Position = UDim2.new(1, -(MARGIN + Circle.size + Tokens.space.gap), 0, TABS_Y),
Size = UDim2.fromOffset(0, TABS_HEIGHT),
AutomaticSize = Enum.AutomaticSize.X,
})
Gui.row(right, Tokens.space.gap, Enum.HorizontalAlignment.Right)
local version = Text.new(scope, right, `v{options.version}`, Tokens.text.small, "faint", { LayoutOrder = 1 })
version.Visible = options.version ~= ""
if options.discord ~= "" then
local button = Action.new(scope, right, { label = "Discord", icon = "discord", height = SIDE_HEIGHT, order = 2 })
button.root.Activated:Connect(host.join)
end
Circle.new(scope, parent, "close", close, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -MARGIN, 0, TABS_Y + (TABS_HEIGHT - Circle.size) / 2) })
end
function Settings.popup(context, first)
local real, host = context.services, context.host
local open = first
return {
width = WIDTH,
height = HEIGHT,
build = function(scope, parent, size, close)
local own = table.clone(real)
own.flags = Bridge.new(scope, real.settings, KEYS)
corner(scope, parent, real, host, close)
local area = Gui.frame(parent, { Position = UDim2.fromOffset(CONTENT_X, CONTENT_Y), Size = UDim2.new(1, -CONTENT_X * 2, 1, -CONTENT_Y - CONTENT_BOTTOM) })
local stage = Stage.new(scope, area, {
services = own,
host = host,
render = context.render,
width = function()
return size.X - CONTENT_X * 2
end,
isShown = function()
return true
end,
fade = "bg",
gutter = GUTTER,
left = GUTTER,
side = BAR_SIDE,
bottom = 0,
rank = Tokens.rank.sheet,
isCentered = true,
})
local builders = {
Customization = function(mount)
Sections.build(mount, Customization.parts(own, host))
end,
General = function(mount)
Sections.build(mount, General.parts(own, host))
end,
Player = function(mount)
Sections.build(mount, Player.parts(own))
end,
Config = function(mount)
Sections.build(mount, Config.parts(real, host))
end,
Updates = Updates.build,
}
local tabs
local function show(name, isInstant)
open = name
tabs.select(table.find(NAMES, name) or 1)
stage.show(name, builders[name], isInstant)
end
tabs = Links.new(scope, parent, {
labels = NAMES,
height = TABS_HEIGHT,
onPick = function(index)
show(NAMES[index])
end,
})
tabs.root.Position = UDim2.fromOffset(MARGIN, TABS_Y)
show(if open and builders[open] then open else NAMES[1], true)
end,
}
end
return table.freeze(Settings)
end
modules["frontend/settings/keybinds"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Settings = import("backend/settings")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Keybind = import("frontend/keybind")
local Row = import("frontend/row")
local View = import("frontend/view")
local Button = import("frontend/button")
local MOST = 8
local MENU = "menu"
local Keybinds = {}
local function named(mount)
local found = {}
for id, key in mount.services.settings.binds do
local control = mount.services.schema.controls[id]
if key ~= "" and id ~= MENU and control then
table.insert(found, { id = id, name = View.read(control.name) })
end
end
table.sort(found, function(a, b)
return a.name < b.name
end)
return found
end
local function clear(mount)
local settings = mount.services.settings
for id in settings.binds do
Settings.setBind(settings, id, nil)
end
end
local function list(mount)
local entries = named(mount)
if #entries == 0 then
Row.new(mount, { kind = "label", name = "No keybinds yet", text = "Add one with the key box on an option" })
end
for i = 1, math.min(#entries, MOST) do
local entry = entries[i]
local row = Row.new(View.within(mount, mount.parent, nil, i), { kind = "label", name = entry.name })
Keybind.option(mount, row.slot, entry.id, 4)
end
if #entries > MOST then
mount.render(View.within(mount, mount.parent, nil, MOST + 1), { kind = "label", text = `+{#entries - MOST} more with a keybind` })
end
end
function Keybinds.fill(mount)
local scope = mount.view.scope
local holder = Gui.stack(mount.parent, 0, { LayoutOrder = 1 })
local current = Cleaner.new(scope)
local function build()
Cleaner.destroy(current)
current = Cleaner.new(scope)
local child = View.within(mount, Cleaner.add(current, Gui.stack(holder, 0)))
child.view = View.nested(mount.view, current)
list(child)
end
Signal.connect(scope, mount.services.settings.bindsChanged, function(_id)
build()
end)
build()
Button.render(View.within(mount, mount.parent, nil, 2), {
kind = "button",
name = "All Keybinds",
text = "Remove every option keybind",
label = "Clear",
onClick = function()
clear(mount)
end,
})
end
return table.freeze(Keybinds)
end
modules["frontend/settings/player"] = function(...)
local import = ...
local Sections = import("frontend/settings/sections")
local MOST = 24
local Player = {}
function Player.parts(services)
local settings = services.settings
local function isOff()
return settings.values.hideName ~= true
end
local controls = {
{ kind = "toggle", name = "Hide Username", text = "Blurs your own username everywhere it shows", flag = "hideName", bindable = false },
{ kind = "segment", name = "Hide Style", text = "How the name is covered", flag = "hideStyle", values = { "Blur", "Block" }, bindable = false, disabled = isOff },
{ kind = "toggle", name = "Apply To Everyone", text = "Blurs other players' names too", flag = "hideEveryone", bindable = false, disabled = isOff },
{ kind = "toggle", name = "Remove Instead Of Blur", text = "Takes the name out instead of blurring it", flag = "hideRemove", bindable = false, disabled = isOff },
{ kind = "input", name = "Custom Text", text = "Shows this text where the name was", flag = "hideText", maxLength = MOST, placeholder = "None", disabled = isOff },
}
local idle = {
{ kind = "toggle", name = "Anti AFK", text = "Stops Roblox from kicking you for being idle", flag = "antiAfk", bindable = false },
}
return { { title = "Privacy", fill = Sections.rows(controls) }, { title = "Activity", fill = Sections.rows(idle) } }
end
return table.freeze(Player)
end
modules["frontend/settings/sections"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local View = import("frontend/view")
local INDENT = 4
local GAP = 6
local ABOVE = 4
local HEAD = 22
local MARK_WIDTH, MARK_HEIGHT = 3, 14

local Sections = {}
local function add(mount, order, part)
local scope = mount.view.scope
local content = View.block(mount.view, mount.parent, order)
local head = Gui.frame(content, { Size = UDim2.new(1, 0, 0, ABOVE + HEAD + GAP), LayoutOrder = 1 })
local middle = ABOVE + HEAD / 2
local mark = Gui.frame(head, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(INDENT, middle), Size = UDim2.fromOffset(MARK_WIDTH, MARK_HEIGHT) })
Paint.fill(scope, mark, "pink")
Gui.corner(mark, Tokens.radius.round)
Text.new(scope, head, part.title, Tokens.text.part, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(INDENT + MARK_WIDTH + Tokens.space.gap, middle) })
local rows = Gui.stack(content, 0, { LayoutOrder = 2 })
part.fill(View.within(mount, rows, "list"))
end
function Sections.build(mount, parts)
for i, part in parts do
add(mount, i, part)
end
end
function Sections.rows(controls)
return function(mount)
for i, control in controls do
mount.render(View.within(mount, mount.parent, nil, i), control)
end
end
end
return table.freeze(Sections)
end
modules["frontend/settings/updates"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Fold = import("frontend/fold")
local Paint = import("frontend/paint")
local Segment = import("frontend/segment")
local Surface = import("frontend/surface")
local Text = import("frontend/text")
local View = import("frontend/view")
local KINDS = { added = "Added", changed = "Changed", removed = "Removed", fixed = "Fixed" }
local ORDER = { "added", "changed", "removed", "fixed" }
local SIDE = 14
local INSET = 4
local LEAD = 3
local Updates = {}
local function linesOf(group)
local found = table.clone(group.lines or {})
for _, kind in ORDER do
for _, text in (group )[kind] or {} do
table.insert(found, `{KINDS[kind]}: {text}`)
end
end
return found
end
local function head(mount, parent, info, isLatest)
local scope, title = mount.view.scope, mount.services.options.title
local card = Surface.card(scope, parent, { LayoutOrder = 1 })
Gui.column(card.frame, 4)
Gui.padding(card.frame, 12, SIDE)
local top = Gui.frame(card.frame, { Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1 })
Text.new(scope, top, `V{info.version}`, Tokens.text.figure, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
if isLatest then
local tag = Text.new(scope, top, "Latest", Tokens.text.tag, "pink", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5), TextXAlignment = Enum.TextXAlignment.Center })
Gui.padding(tag, 3, 8)
Gui.corner(tag, Tokens.radius.small)
Paint.fill(scope, tag, "pink", Tokens.alpha.tagOn)
end
local released = if info.date then ` · Released {info.date}` else ""
Text.new(scope, card.frame, title .. released, Tokens.text.note, "dim", { LayoutOrder = 2 })
end
local function line(mount, parent, text, order)
local label = Text.paragraph(mount.view.scope, parent, text, Tokens.text.body, "dim", { LayoutOrder = order, AutomaticSize = Enum.AutomaticSize.None })
Gui.padding(label, LEAD, SIDE, 0, SIDE)
local function fit()
local width = label.AbsoluteSize.X / Gui.scaleOf(label) - SIDE * 2
if width > 0 then
label.Size = UDim2.new(1, 0, 0, Text.height(text, Tokens.text.body, width) + LEAD * 2)
end
end
label:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
fit()
end
local function group(mount, parent, version, entry, order)
local scope = mount.view.scope
local card = Surface.card(scope, parent, { LayoutOrder = order })
local lines = linesOf(entry)
local title = entry.title or "Changes"
Fold.new(mount, card.frame, {
id = `updates/{version}/{title}`,
title = title,
count = #lines,
note = tostring(#lines),
isFlush = true,
isOpen = false,
order = 1,
build = function(body)
Gui.padding(body, 2, 0, 8, 0)
for i, text in lines do
line(mount, body, text, i)
end
end,
})
end
local function show(mount, parent, info, isLatest, closing)
head(mount, parent, info, isLatest)
local groups = table.clone(info.groups or {})
if info.lines then
table.insert(groups, { title = "Changes", lines = info.lines })
end
for i, entry in groups do
group(mount, parent, info.version, entry, i + 1)
end
if closing then
Gui.padding(Text.paragraph(mount.view.scope, parent, closing, Tokens.text.note, "dim", { LayoutOrder = #groups + 2 }), 2, 6)
end
end
function Updates.build(mount)
local options = mount.services.options
local content = mount.services.content.updates or { version = options.version }
local releases = { content }
for _, older in content.history or {} do
table.insert(releases, older)
end
local scope = mount.view.scope
local holder = Gui.stack(View.block(mount.view, mount.parent, 2), Tokens.space.snug)
Gui.padding(holder, 0, INSET)
local current = Cleaner.new(scope)
local function pick(index)
Cleaner.destroy(current)
current = Cleaner.new(scope)
local child = View.within(mount, Cleaner.add(current, Gui.stack(holder, Tokens.space.snug)))
child.view = View.nested(mount.view, current)
show(child, child.parent, releases[index], index == 1, if index == 1 then content.closing else nil)
end
if #releases > 1 then
local labels = {}
for _, info in releases do
table.insert(labels, `V{info.version}`)
end
local pills = Gui.frame(View.block(mount.view, mount.parent, 1), { Size = UDim2.new(1, 0, 0, 28) })
Gui.padding(pills, 0, INSET)
local segment = Segment.new(scope, pills, { labels = labels, onPick = pick })
segment.select(1)
end
pick(1)
end
return table.freeze(Updates)
end
modules["frontend/sheet"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Kinds = import("shared/kinds")
local Surface = import("frontend/surface")
local View = import("frontend/view")
local WRAPPERS = { label = true, pair = true, advanced = true, chips = true }
local OWN_BLOCKS = { cards = true, list = true, palette = true, hero = true, matrix = true }
local PADDING = 4
local Sheet = {}
local function isGrouped(control)
return (Kinds.controls[control.kind] or WRAPPERS[control.kind]) == true and not (control.kind == "label" and (control.boxed or control.divider))
end
local function box(mount, order)
local content = View.block(mount.view, mount.parent, order)
local card = Surface.card(mount.view.scope, content)
local rows = Gui.stack(card.frame, 0)
Gui.padding(rows, PADDING, 0)
return rows
end
function Sheet.rows(mount, controls)
local open = nil
for index, control in controls do
if control.kind == "label" and control.newCard then
open = nil
end
if isGrouped(control) then
local rows = open or box(mount, index)
open = rows
mount.render(View.within(mount, rows, "card", index, mount.width), control)
else
open = nil
local parent = if OWN_BLOCKS[control.kind] then mount.parent else View.block(mount.view, mount.parent, index)
mount.render(View.within(mount, parent, "page", index), control)
end
end
end
return table.freeze(Sheet)
end
modules["frontend/shown"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Motion = import("backend/motion")
local Shown = {}
local function isShown(item)
local current = item
while current and current:IsA("GuiObject") do
if not current.Visible then
return false
end
current = current.Parent
end
return current ~= nil and current:IsA("LayerCollector") and current.Enabled
end
Shown.is = isShown
local function watch(scope, item, changed)
local own = Cleaner.new(scope)
local state = false
local function check()
local now = isShown(item)
if now ~= state then
state = now
changed(now)
end
end
local function bind()
Cleaner.destroy(own)
own = Cleaner.new(scope)
local current = item
while current and current:IsA("GuiObject") do
Cleaner.add(own, current:GetPropertyChangedSignal("Visible"):Connect(check))
current = current.Parent
end
check()
end
Cleaner.add(scope, item.AncestryChanged:Connect(bind))
bind()
end
Shown.watch = watch
function Shown.loop(scope, item, run)
local own = nil
watch(scope, item, function(visible)
if own then
Cleaner.destroy(own)
own = nil
end
if visible then
local fresh = Cleaner.new(scope)
own = fresh
Motion.loop(fresh, run)
end
end)
end
return table.freeze(Shown)
end
modules["frontend/slider"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Tokens = import("shared/tokens")
local Columns = import("frontend/columns")
local Field = import("frontend/field")
local Row = import("frontend/row")
local Text = import("frontend/text")
local View = import("frontend/view")
local Track = import("frontend/slider/track")
local Number = import("frontend/slider/number")
local SHARE = 0.28
local NARROWEST, WIDEST = 90, 160
local BOX = 48
local BOX_ROOM = 24
local NUDGE = 0.02
local Slider = {}
function Slider.render(mount, control)
local view, flags, flag = mount.view, mount.services.flags, control.flag 
local row = Row.new(mount, control)
local function read()
return tonumber(Flags.get(flags, flag)) or control.min
end
local function write(value, isTyped)
Flags.set(flags, flag, Number.snap(control, value, isTyped))
View.refresh(view)
end
local track = Track.new(view.scope, row.slot, {
width = math.clamp(math.floor(mount.width * SHARE), NARROWEST, WIDEST),
order = 4,
onShare = function(share)
write(control.min + (control.max - control.min) * share, false)
end,
onNudge = function(direction)
local stride = math.max(Number.step(control), (control.max - control.min) * NUDGE)
write(read() + direction * stride, false)
end,
})
Columns.watch(view.scope, row.root, function(width)
track.root.Size = UDim2.fromOffset(math.clamp(math.floor(width * SHARE), NARROWEST, WIDEST), track.root.Size.Y.Offset)
end)
local field = Field.new(view.scope, row.slot, {
width = math.max(BOX, math.ceil(math.max(Text.width(Number.format(control, control.min), Tokens.text.button), Text.width(Number.format(control, control.max), Tokens.text.button))) + BOX_ROOM),
center = true,
order = 5,
onCommit = function(typed)
local value = tonumber(string.match(typed, "-?[%d%.]+"))
if value then
write(value, true)
end
return value ~= nil
end,
})
View.watch(view, function()
local value = read()
track.show(math.clamp((value - control.min) / math.max(control.max - control.min, 1e-6), 0, 1))
field.show(Number.format(control, value))
end)
return row.root
end
return table.freeze(Slider)
end
modules["frontend/slider/number"] = function(...)
local FINE = 0.01
local Number = {}
function Number.step(control)
return control.step or if control.float then FINE else 1
end
function Number.snap(control, value, isTyped)
local step = Number.step(control)
local snapped = control.min + math.floor((value - control.min) / step + 0.5) * step
if not (isTyped and control.unclamped) then
snapped = math.clamp(snapped, control.min, control.max)
end
return math.floor(snapped * 10000 + 0.5) / 10000
end
function Number.format(control, value)
if control.format then
return control.format(value)
end
local step = Number.step(control)
if step >= 1 then
return string.format("%d", math.floor(value + 0.5))
end
return string.format(if step < 0.1 then "%.2f" else "%.1f", value)
end
return table.freeze(Number)
end
modules["frontend/slider/track"] = function(...)
local import = ...
local Gamepad = import("backend/gamepad")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local HEIGHT = 20
local BAR = 4
local KNOB = 12
local GROWN = 1.22
local TILT = 0.01
local FOLLOW = 20
local SETTLED = 0.001


local Track = {}
function Track.new(scope, parent, options)
local root = Gui.button(parent, { Size = UDim2.fromOffset(options.width, HEIGHT), LayoutOrder = options.order or 0 })
local bar = Gui.frame(root, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, BAR) })
Paint.fill(scope, bar, "ink", Tokens.alpha.ghostHover)
Gui.corner(bar, Tokens.radius.round)
local filled = Gui.frame(bar, { Size = UDim2.fromScale(0, 1), BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1) })
Gui.corner(filled, Tokens.radius.round)
local gradient = Gui.make("UIGradient", {}, filled)
local knob = Gui.frame(bar, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(KNOB, KNOB), ZIndex = 2 })
Paint.fill(scope, knob, "ink")
Gui.corner(knob, Tokens.radius.round)
Theme.paint(scope, function(palette)
gradient.Color = ColorSequence.new(palette.wing, palette.pink)
end)
local size = Gui.scale(knob)
local over = nil
local isGliding, isHeld = false, false
local function tilt()
local isMoving = isGliding or isHeld or (over ~= nil and over.current > 0)
knob.Rotation = if isMoving then TILT else 0
end
over = Hover.driven(scope, root, function(share)
size.Scale = 1 + (GROWN - 1) * share
tilt()
end)
local aim = 0
local shown = Motion.follow(scope, 0, FOLLOW, SETTLED, function(share)
filled.Size = UDim2.fromScale(share, 1)
knob.Position = UDim2.fromScale(share, 0.5)
isGliding = share ~= aim
tilt()
end)
local isFirst = true
local left, wide = 0, 1
local function pick(atX)
options.onShare(math.clamp((atX - left) / wide, 0, 1))
end
Pointer.drag(scope, root, function(start)
isHeld = true
left, wide = root.AbsolutePosition.X, math.max(root.AbsoluteSize.X, 1)
pick(start.X)
return function(_offset, at)
pick(at.X)
end, function()
isHeld = false
tilt()
end
end)
Gamepad.onNudge(scope, root, options.onNudge)
return {
root = root,
show = function(share)
aim = share
if isFirst then
isFirst = false
shown.set(share)
else
shown.to(share)
end
end,
}
end
return table.freeze(Track)
end
modules["frontend/soft"] = function(...)
local import = ...
local Theme = import("backend/theme")
local Assets = import("backend/assets")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Data = import("frontend/soft/softData")
local Soft = {}
function Soft.shadow(scope, parent, alpha)
local spread = Data.spread
local shadow = Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = Assets.file(Data.shadow),
ScaleType = Enum.ScaleType.Slice,
SliceCenter = Data.slice,
Position = UDim2.fromOffset(-spread, -spread / 2),
Size = UDim2.new(1, spread * 2, 1, spread * 2),
ZIndex = 0,
})
Paint.image(scope, shadow, "shade", alpha or Tokens.alpha.shadow)
Theme.paint(scope, function(palette)
shadow.Visible = not palette.isGlass
end)
shadow.Parent = parent
return shadow
end
function Soft.dot(scope, parent, tone, size, alpha)
local dot = Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = Assets.file(Data.dot),
AnchorPoint = Vector2.new(0.5, 0.5),
Size = UDim2.fromOffset(size, size),
})
Paint.image(scope, dot, tone, alpha)
dot.Parent = parent
return dot
end
function Soft.flake(parent, size, variant, alpha)
local cell = Data.flakeSize
local index = (variant - 1) % Data.flakeCount
return Gui.make("ImageLabel", {
BackgroundTransparency = 1,
Image = Assets.file(Data.flakes),
ImageRectOffset = Vector2.new(index * cell, 0),
ImageRectSize = Vector2.new(cell, cell),
ImageTransparency = 1 - alpha,
AnchorPoint = Vector2.new(0.5, 0.5),
Size = UDim2.fromOffset(size, size),
}, parent)
end
return table.freeze(Soft)
end
modules["frontend/soft/softData"] = function(...)
return table.freeze({
shadow = { name = "shadow-7a43ab3d.png", data = "" },
slice = Rect.new(54, 54, 74, 74),
spread = 40,
dot = { name = "dot-767a57c5.png", data = "" },
flakes = { name = "flakes-0e539a05.png", data = "" },
flakeSize = 96,
flakeCount = 3,
frost = { name = "frost-5c03b2a1.png", data = "" },
frostSize = 256,
glow = { name = "glow-ad822949.png", data = "" },
glowSize = 256,
})
end
modules["frontend/stage/enter"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Tokens = import("shared/tokens")
local Reveal = import("frontend/reveal")
local ARRIVE_SCALE, CENTER_SCALE = 0.985, 0.965
local SLIDE = 22
local MOST_STAGGERED = 8
local FADE, CENTER_FADE = 0.75, 0.42
local CENTER_STAGGER = 0.04
local RISE, RISE_TIME = 14, 0.8

local Enter = {}
function Enter.new(scope, holder, view, isCentered)
local blocks = {}
local slides = {}
local arriveScale = if isCentered then CENTER_SCALE else ARRIVE_SCALE
local function blockTween(block)
local tween = blocks[block]
if not tween then
local fresh = Reveal.tween(scope, block.holder, block.content, arriveScale, 1)
blocks[block] = fresh
return fresh
end
return tween
end
local function slideTween(item)
local tween = slides[item]
if not tween then
local fresh = Motion.value(scope, 1, function(share)
item.Position = UDim2.fromOffset(-SLIDE * (1 - share), 0)
end)
slides[item] = fresh
return fresh
end
return tween
end
local rest = UDim2.new()
local rise = Motion.value(scope, 1, function(share)
if share < 1 then
holder.Position = rest + UDim2.fromOffset(0, math.floor(RISE * (1 - share) + 0.5))
end
end)
local function play(tween, index, duration, curve, step)
Motion.set(tween, 0)
Motion.to(tween, 1, duration, curve, (math.min(index, MOST_STAGGERED) - 1) * step)
end
return {
arrive = function(isInstant)
holder.Visible = true
if isInstant or Motion.isCalm() then
return
end
if not isCentered then
rest = holder.Position
Motion.set(rise, 0)
Motion.to(rise, 1, RISE_TIME, "expoOut", nil, function()
holder.Position = rest
end)
end
local duration = if isCentered then CENTER_FADE else FADE
local curve = if isCentered then "silky" else "css"
local step = if isCentered then CENTER_STAGGER else Tokens.time.stagger
for index, block in view.blocks do
play(blockTween(block), index, duration, curve, step)
end
for index, item in view.slides do
play(slideTween(item), index, Tokens.time.rowEnter, "expoOut", Tokens.time.rowStagger)
end
end,
leave = function(done)
holder.Visible = false
done()
end,
hide = function()
holder.Visible = false
end,
}
end
return table.freeze(Enter)
end
modules["frontend/stage"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Footer = import("frontend/footer")
local Scroll = import("frontend/scroll")
local View = import("frontend/view")
local Enter = import("frontend/stage/enter")
local RIGHT = 11
local BOTTOM = 14
local TOP = 2
local LEFT = 3
local GAP = 10




















local Stage = {}
local function make(scope, root, context, key, build)
local own = Cleaner.new(scope)
local holder = Gui.frame(nil, { Name = key, Size = UDim2.fromScale(1, 1), Visible = false })
Cleaner.add(own, holder)
local inner = Gui.frame(holder, { Size = UDim2.fromScale(1, 1) })
local scroll = Scroll.new(own, inner, { rank = context.rank or Tokens.rank.page, fade = context.fade, side = context.side or Scroll.centred(RIGHT) })
local content = Gui.stack(scroll.frame, GAP)
local gutter = context.gutter or RIGHT
local left = context.left or LEFT
Gui.padding(content, TOP, gutter, context.bottom or BOTTOM, left)
local view = View.new(own)
holder.Parent = root
build({
services = context.services,
host = context.host,
view = view,
parent = content,
surface = "page",
order = 0,
width = context.width() - gutter - left,
render = context.render,
})
return { key = key, holder = holder, scope = own, view = view, scroll = scroll, enter = Enter.new(own, holder, view, context.isCentered) }
end
function Stage.new(scope, parent, context)
local root = Gui.frame(parent, { Name = "Stage", Size = UDim2.fromScale(1, 1), ClipsDescendants = true })
local sheets = {}
local current = nil
local onScreen = nil
local function place(sheet, top)
sheet.holder.Position = UDim2.fromOffset(0, top)
local bottom = if sheet.view.footer then Footer.height else 0
sheet.holder.Size = UDim2.new(1, 0, 1, -top - bottom)
end
local function show(key, build, isInstant, top)
local old = current
if old and old.key == key and sheets[key] == old then
place(old, top or 0)
return old
end
local sheet = sheets[key]
if not sheet then
local fresh = make(scope, root, context, key, build)
sheets[key] = fresh
View.live(fresh.view, context.services, function()
return current == fresh and context.isShown()
end)
sheet = fresh
end
local chosen = sheet 
place(chosen, top or 0)
current = chosen
View.refresh(chosen.view)
chosen.scroll.scrollTo(0, true)
local function enter()
if current == chosen then
onScreen = chosen
chosen.enter.arrive(isInstant == true)
end
end
local leaving = onScreen
if leaving and leaving ~= chosen and not leaving.scope.closed then
if old and old ~= leaving then
old.enter.hide()
end
leaving.enter.leave(enter)
else
enter()
end
return chosen
end
return {
root = root,
show = show,
drop = function(prefix)
for key, sheet in sheets do
if string.sub(key, 1, #prefix) == prefix then
sheets[key] = nil
if current == sheet then
current = nil
end
Cleaner.destroy(sheet.scope)
end
end
end,
}
end
return table.freeze(Stage)
end
modules["frontend/surface"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Text = import("frontend/text")

local Surface = {}
function Surface.card(scope, parent, props, radius)
local frame = Gui.frame(nil, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
for key, value in props or {} do
(frame )[key] = value
end
Paint.fill(scope, frame, "solid", Tokens.alpha.glass)
Gui.corner(frame, radius or Tokens.radius.large)
local stroke = Paint.edge(scope, frame, "ink")
frame.Parent = parent
return { frame = frame, stroke = stroke }
end
function Surface.line(scope, parent, order)
local line = Gui.frame(parent, { Size = UDim2.new(1, 0, 0, 1), LayoutOrder = order or 0 })
Paint.fill(scope, line, "ink", Tokens.alpha.line)
return line
end
function Surface.label(scope, parent, value, order)
return Text.new(scope, parent, value, Tokens.text.heading, "ink", { LayoutOrder = order or 0 })
end
return table.freeze(Surface)
end
modules["frontend/swap"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local OUT_SCALE = 0.82
local IN_SCALE = 0.75
local Swap = {}
function Swap.new(scope, label)
local scale = Gui.scale(label)
local small = OUT_SCALE
local share = Motion.value(scope, 1, function(value)
label.TextTransparency = math.clamp(1 - value, 0, 1)
scale.Scale = small + (1 - small) * value
end)
local wanted = label.Text
return function(value)
if value == wanted then
return
end
local isFirst = wanted == ""
wanted = value
local function enter()
if share.current <= 0.001 then
small = IN_SCALE
Motion.set(share, 0)
end
label.Text = wanted
Motion.to(share, 1, Tokens.time.swapIn, "expoOut")
end
if isFirst then
label.Text = value
return
end
if share.current >= 0.999 then
small = OUT_SCALE
end
Motion.to(share, 0, Tokens.time.swapOut, "powerIn", nil, enter)
end
end
return table.freeze(Swap)
end
modules["frontend/text"] = function(...)
local import = ...
local Env = import("backend/env")
local Gui = import("shared/gui")
local Paint = import("frontend/paint")
local FACES = {
text = Enum.Font.Gotham,
medium = Enum.Font.GothamMedium,
display = Enum.Font.GothamSemibold,
}
local ROOM = Vector2.new(10000, 10000)
local GROWTH = 1.21
local textService = Env.service("TextService")
local fonts = {}
local Text = {}
local function faceFont(name)
local font = fonts[name]
if not font then
font = Font.fromEnum(FACES[name])
fonts[name] = font
end
return font
end
function Text.size(style)
return math.floor(style.size * GROWTH + 0.5)
end
function Text.width(value, style)
return textService:GetTextSize(value, Text.size(style), FACES[style.face], ROOM).X
end
function Text.height(value, style, width)
return textService:GetTextSize(value, Text.size(style), FACES[style.face], Vector2.new(width, ROOM.Y)).Y
end
function Text.calm(value)
if value ~= string.upper(value) then
return value
end
return string.upper(string.sub(value, 1, 1)) .. string.lower(string.sub(value, 2))
end
function Text.apply(instance, style)
instance.FontFace = faceFont(style.face)
instance.TextSize = Text.size(style)
end
function Text.new(scope, parent, value, style, tone, props)
local label = Gui.make("TextLabel", {
BackgroundTransparency = 1,
BorderSizePixel = 0,
Text = value,
TextXAlignment = Enum.TextXAlignment.Left,
AutomaticSize = Enum.AutomaticSize.XY,
Size = UDim2.new(),
})
Text.apply(label, style)
Paint.text(scope, label, tone)
for key, set in props or {} do
(label )[key] = set
end
label.Parent = parent
return label
end
function Text.paragraph(scope, parent, value, style, tone, props)
local label = Text.new(scope, parent, value, style, tone, {
AutomaticSize = Enum.AutomaticSize.Y,
Size = UDim2.fromScale(1, 0),
TextWrapped = true,
TextYAlignment = Enum.TextYAlignment.Top,
})
for key, set in props or {} do
(label )[key] = set
end
return label
end
return table.freeze(Text)
end
modules["frontend/themes"] = function(...)
local import = ...
local Settings = import("backend/settings")
local Motion = import("backend/motion")
local Signal = import("backend/signal")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Columns = import("frontend/columns")
local Hover = import("frontend/hover")
local Paint = import("frontend/paint")
local Scroll = import("frontend/scroll")
local Text = import("frontend/text")
local Sheet = import("frontend/popups/sheet")
local CARD = 48
local DOT = 14
local DOT_GAP = 4
local DOTS = 4 * DOT + 3 * DOT_GAP
local SIDE = 16
local MIDDLE = 14
local COLUMNS = 2
local Themes = {}
local WARNING = { "Make sure you are on max graphics", "or the blur won't work." }
local function card(scope, parent, settings, palette, order, warn)
local button = Gui.button(parent, { LayoutOrder = order })
local face = Gui.frame(button, { Size = UDim2.fromScale(1, 1) })
Gui.corner(face, Tokens.radius.normal)
local edge = Gui.stroke(face)
Text.new(scope, face, palette.name, Tokens.text.card, "ink", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, SIDE, 0.5, 0) })
local dots = Gui.frame(face, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -SIDE, 0.5, 0), Size = UDim2.fromOffset(0, DOT), AutomaticSize = Enum.AutomaticSize.X })
Gui.row(dots, DOT_GAP)
for i, colour in { palette.bg, palette.wing, palette.pink, palette.ink } do
local dot = Gui.frame(dots, { Size = UDim2.fromOffset(DOT, DOT), BackgroundTransparency = 0, BackgroundColor3 = colour, LayoutOrder = i })
Gui.corner(dot, Tokens.radius.round)
Gui.stroke(dot).Transparency = 1 - Tokens.alpha.lineStrong
end
local hover = nil
local active = nil
local function draw(_share, current)
local over = if hover then hover.current else 0
local on = if active then active.current else 0
local lit = math.max(over, on)
face.BackgroundColor3 = current.solid:Lerp(current.wing, on * 0.55)
face.BackgroundTransparency = 1 - Tokens.alpha.glass
edge.Color = current.ink:Lerp(current.pink, lit)
edge.Thickness = Tokens.size.stroke + (Tokens.size.outline - Tokens.size.stroke) * lit
edge.Transparency = 1 - (Tokens.alpha.line + (Tokens.alpha.hoverOutline - Tokens.alpha.line) * lit)
end
hover = Hover.driven(scope, button, draw)
active = Paint.driven(scope, if settings.values.theme == palette.name then 1 else 0, draw)
Signal.connect(scope, settings.changed, function(key)
if key == "theme" then
Motion.to(active , if settings.values.theme == palette.name then 1 else 0, Tokens.time.hover, "css")
end
end)
button.Activated:Connect(function()
local isNew = settings.values.theme ~= palette.name
Settings.set(settings, "theme", palette.name)
if isNew and palette.isGlass then
warn()
end
end)
end
function Themes.popup(context)
local settings = context.services.settings
local names = Theme.names()
local widest = 0
for _, name in names do
widest = math.max(widest, Text.width(name, Tokens.text.card))
end
local gap = Tokens.space.gap
local cardWidth = math.ceil(SIDE + widest + MIDDLE + DOTS + SIDE)
local rows = math.ceil(#names / COLUMNS)
local pad = Sheet.pad
local need = Sheet.head + rows * CARD + (rows - 1) * gap + pad
return {
width = COLUMNS * cardWidth + (COLUMNS - 1) * gap + pad * 2,
height = need,
isOver = true,
build = function(scope, parent, size, close)
Sheet.heading(scope, parent, pad, "Themes", "Colors of the whole menu")
Sheet.closer(scope, parent, close)
local area = Gui.frame(parent, { Position = UDim2.fromOffset(pad, Sheet.head), Size = UDim2.new(1, -pad * 2, 1, -Sheet.head - pad) })
local holder = area
local isScrolling = size.Y < need
if isScrolling then
area.Size += UDim2.fromOffset(pad, 0)
holder = Scroll.new(scope, area, { rank = Tokens.rank.sheet, side = Scroll.centred(pad), fade = "bg" }).frame
end
local grid = Gui.frame(holder, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
Columns.grid(grid, COLUMNS, gap, CARD)
if isScrolling then
Gui.padding(grid, Tokens.size.outline, pad - Tokens.size.stroke, Tokens.size.outline, Tokens.size.outline)
end
for i, name in names do
card(scope, grid, settings, Theme.find(name), i, function()
context.host.openPopup("info", { title = name, lines = WARNING })
end)
end
end,
}
end
return table.freeze(Themes)
end
modules["frontend/tile"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Theme = import("backend/theme")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Checkbox = import("frontend/checkbox")
local Hover = import("frontend/hover")
local Icons = import("frontend/icons")
local Paint = import("frontend/paint")
local Press = import("frontend/press")
local Text = import("frontend/text")
local SIDE = 13
local PADDING = 11
local BADGE = 30
local BADGE_ICON = 16
local CAP_HEIGHT = 20







local Tile = {}
local function keycap(scope, parent, onCap)
local cap = Gui.button(parent, {
Name = "Keycap",
AnchorPoint = Vector2.new(1, 0),
Position = UDim2.new(1, -PADDING + 3, 0, PADDING - 4),
Size = UDim2.fromOffset(0, CAP_HEIGHT),
AutomaticSize = Enum.AutomaticSize.X,
ZIndex = 6,
})
Text.apply(cap, Tokens.text.tag)
cap.TextXAlignment = Enum.TextXAlignment.Center
cap.TextYAlignment = Enum.TextYAlignment.Center
Gui.padding(cap, 0, 8)
Gui.corner(cap, Tokens.radius.small)
local capEdge = Gui.stroke(cap, 1)
local isCapturing = false
local capHover = nil
local function drawCap(palette)
local over = if capHover then capHover.current else 0
if isCapturing then
cap.BackgroundColor3 = palette.pink
cap.BackgroundTransparency = 1 - Tokens.alpha.tagOn * 1.8
cap.TextColor3 = palette.ink
capEdge.Color = palette.pink
capEdge.Transparency = 1 - Tokens.alpha.hoverOutline
else
cap.BackgroundColor3 = palette.ink
cap.BackgroundTransparency = 1 - (Tokens.alpha.tag + (Tokens.alpha.tagOn - Tokens.alpha.tag) * over)
cap.TextColor3 = palette.dim:Lerp(palette.ink, over)
capEdge.Color = palette.ink:Lerp(palette.pink, over)
capEdge.Transparency = 1 - (Tokens.alpha.line + (Tokens.alpha.lineStrong - Tokens.alpha.line) * over)
end
end
capHover = Hover.driven(scope, cap, function(_share, palette)
drawCap(palette)
end)
if onCap then
cap.Activated:Connect(onCap)
end
return cap, function(capturing)
if capturing ~= isCapturing then
isCapturing = capturing
drawCap(Theme.current())
end
end
end
function Tile.new(scope, parent, options)
local root = Gui.button(parent, { Size = UDim2.fromScale(1, 1), LayoutOrder = options.order or 0 })
local back = Press.back(root, Tokens.radius.large)
local face = Gui.frame(root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) })
local edge = Gui.stroke(back)
local body = Gui.frame(face, { Size = UDim2.fromScale(1, 1) })
Gui.padding(body, PADDING, SIDE)
Gui.row(body, Tokens.space.pad).VerticalAlignment = Enum.VerticalAlignment.Center
local badge = if options.icon then Gui.frame(body, { Size = UDim2.fromOffset(BADGE, BADGE), LayoutOrder = 1 }) else nil
local image = nil 
if badge then
Gui.corner(badge, Tokens.radius.normal)
Paint.fill(scope, badge, "pink", Tokens.alpha.tag)
image = Icons.new(scope, badge, options.icon , "pink", BADGE_ICON, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
end
local words = Gui.frame(body, { Size = UDim2.fromScale(0, 1), LayoutOrder = 2 })
Gui.make("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }, words)
local list = Gui.column(words, 3)
list.VerticalAlignment = Enum.VerticalAlignment.Center
local check = if options.isChecked then Checkbox.new(scope, body, 3) else nil
if check then
check.root.Active = false
end
local title = Text.new(scope, words, options.title, Tokens.text.card, "ink", { LayoutOrder = 1, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromScale(1, 0), TextTruncate = Enum.TextTruncate.AtEnd })
local note = Text.new(scope, words, options.text or "", Tokens.text.note, "faint", {
LayoutOrder = 2,
AutomaticSize = Enum.AutomaticSize.Y,
Size = UDim2.fromScale(1, 0),
TextWrapped = true,
TextTruncate = Enum.TextTruncate.AtEnd,
})
note.Visible = options.text ~= nil
local cap, setCapState
if options.cap then
cap, setCapState = keycap(scope, face, options.onCap)
cap.Text = options.cap
end
local hover = nil
local active = nil
local press = nil
local function draw(_share, palette)
local over = if hover then hover.current else 0
local on = if active then active.current else 0
back.BackgroundColor3 = palette.solid:Lerp(palette.wing, on * 0.55)
back.BackgroundTransparency = 1 - Tokens.alpha.glass
local lit = math.max(over, on)
edge.Color = palette.ink:Lerp(palette.pink, lit)
edge.Thickness = Tokens.size.stroke + (Tokens.size.outline - Tokens.size.stroke) * lit
edge.Transparency = 1 - (Tokens.alpha.line + (Tokens.alpha.hoverOutline - Tokens.alpha.line) * lit)
title.TextColor3 = palette.ink
local sunk = if press then press.current else 0
title.TextTransparency = Press.fade(0, sunk)
note.TextTransparency = Press.fade(0, sunk)
if image then
image.ImageColor3 = palette.pink
image.ImageTransparency = Press.fade(0, sunk)
end
end
hover = Hover.driven(scope, root, draw)
active = Paint.driven(scope, 0, draw)
press = Press.driven(scope, root, back, draw)
return {
root = root,
setActive = function(isActive)
Motion.to(active , if isActive then 1 else 0, Tokens.time.hover, "css")
if check then
check.set(isActive)
end
end,
setText = function(value)
if note.Text ~= value then
note.Text = value
note.Visible = value ~= ""
end
end,
setCap = function(value, capturing)
if cap then
if cap.Text ~= value then
cap.Text = value
end
if setCapState then
setCapState(capturing == true)
end
end
end,
}
end
return table.freeze(Tile)
end
modules["frontend/toggle"] = function(...)
local import = ...
local Flags = import("backend/flags")
local Schema = import("backend/schema")
local Announce = import("frontend/announce")
local Checkbox = import("frontend/checkbox")
local Row = import("frontend/row")
local View = import("frontend/view")
local Toggle = {}
function Toggle.box(mount, control, trigger, parent, order)
local flags, flag = mount.services.flags, control.flag 
local box = Checkbox.new(mount.view.scope, parent, order)
local function flip()
local isOn = Flags.get(flags, flag) ~= true
Flags.set(flags, flag, isOn)
Announce.toggled(mount.services, mount.host, control, isOn)
end
if trigger then
trigger.Activated:Connect(flip)
end
box.root.Activated:Connect(flip)
View.watch(mount.view, function()
box.set(Flags.get(flags, flag) == true)
end)
end
function Toggle.render(mount, control)
local row = Row.new(mount, control, { bind = Schema.bindId(control) })
Toggle.box(mount, control, row.root, row.slot, 4)
return row.root
end
return table.freeze(Toggle)
end
modules["frontend/view"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local TICK = 0.1
local View = {}
function View.new(scope)
return { scope = scope, refreshers = {}, roots = {}, blocks = {}, slides = {} }
end
function View.watch(view, refresh)
table.insert(view.refreshers, refresh)
Cleaner.add(view.scope, function()
local at = table.find(view.refreshers, refresh)
if at then
table.remove(view.refreshers, at)
end
end)
refresh()
end
function View.refresh(view)
for _, refresh in view.refreshers do
refresh()
end
end
function View.live(view, services, isShown)
local isQueued = false
local function queue()
if isQueued or not isShown() then
return
end
isQueued = true
task.defer(function()
isQueued = false
if not view.scope.closed then
View.refresh(view)
end
end)
end
Signal.connect(view.scope, services.flags.changed, queue)
Signal.connect(view.scope, services.settings.changed, queue)
Signal.connect(view.scope, services.settings.bindsChanged, queue)
Signal.connect(view.scope, services.binds.captureChanged, queue)
Cleaner.add(view.scope, task.spawn(function()
while true do
task.wait(TICK)
if isShown() then
View.refresh(view)
end
end
end))
end
function View.within(mount, parent, surface, order, width)
local child = table.clone(mount)
child.width = width or mount.width
child.parent = parent
child.surface = surface or mount.surface
child.order = order or 0
return child
end
function View.nested(parent, scope)
local child = View.new(scope)
local function relay()
View.refresh(child)
end
table.insert(parent.refreshers, relay)
Cleaner.add(scope, function()
local at = table.find(parent.refreshers, relay)
if at then
table.remove(parent.refreshers, at)
end
end)
return child
end
function View.block(view, parent, order)
local holder = Gui.frame(parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order })
local content = Gui.stack(holder, 0)
table.insert(view.blocks, { holder = holder, content = content })
return content
end
function View.read(value)
if type(value) == "function" then
return value()
end
return value or ""
end
function View.text(view, label, value)
if type(value) ~= "function" then
label.Text = value or ""
return
end
View.watch(view, function()
local text = value()
if label.Text ~= text then
label.Text = text
end
end)
end
return table.freeze(View)
end
modules["frontend/watermark"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Live = import("backend/live")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Settings = import("backend/settings")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Bird = import("frontend/bird")
local Hover = import("frontend/hover")
local Press = import("frontend/press")
local Icons = import("frontend/icons")
local Outline = import("frontend/outline")
local Paint = import("frontend/paint")
local Reveal = import("frontend/reveal")
local Shown = import("frontend/shown")
local Text = import("frontend/text")
local MARGIN = 16
local HEIGHT = 34
local BUTTON = 24
local GAP = 10
local UNIT_GAP = 3
local EDGE = 14
local RULE = 0.48
local RULE_ALPHA = 0.35
local FIRST_SAMPLE = 0.5
local GLIDE = 0.35
local FROM_SCALE = 0.94
local DISCORD_ICON = 15
local TOLERANCE = 0.4
local SNAP = 0.45
local CUSTOM = "Custom"
local Watermark = {}
local function rule(scope, parent, order)
local line = Gui.frame(parent, { Size = UDim2.new(0, 1, RULE, 0), LayoutOrder = order })
Paint.fill(scope, line, "dim", RULE_ALPHA)
end
local function reading(scope, parent, unit, order)
local slot = Gui.frame(parent, { Size = UDim2.fromOffset(0, HEIGHT), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order })
Gui.row(slot, UNIT_GAP).VerticalAlignment = Enum.VerticalAlignment.Center
local number = Text.new(scope, slot, "", Tokens.text.label, "ink", {
LayoutOrder = 1,
AutomaticSize = Enum.AutomaticSize.Y,
Size = UDim2.new(),
TextXAlignment = Enum.TextXAlignment.Left,
})
Text.new(scope, slot, unit, Tokens.text.label, "dim", { LayoutOrder = 2 })
local width = Motion.value(scope, 0, function(wide)
number.Size = UDim2.fromOffset(math.floor(wide + 0.5), 0)
end)
return function(value)
local text = tostring(value)
number.Text = text
local wanted = math.ceil(Text.width(string.rep("0", #text), Tokens.text.label))
if width.current == 0 then
Motion.set(width, wanted)
else
Motion.to(width, wanted, GLIDE, "expoOut")
end
end
end
local function join(scope, parent, host, order)
local button = Gui.button(parent, { Size = UDim2.fromOffset(BUTTON, BUTTON), LayoutOrder = order })
local back = Press.back(button, Tokens.radius.normal)
local icon = Icons.new(scope, button, "discord", "ink", DISCORD_ICON, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
Hover.driven(scope, button, function(share, palette)
back.BackgroundColor3 = palette.pink
back.BackgroundTransparency = 1 - (0.25 + 0.4 * share)
icon.ImageColor3 = palette.ink:Lerp(palette.onInk, share)
end)
Press.driven(scope, button, back, function(sunk)
icon.ImageTransparency = Press.fade(0, sunk)
end)
button.Activated:Connect(host.join)
end
local function move(scope, screen, holder, handle, settings)
local saved = Vector2.new(settings.values.watermarkX, settings.values.watermarkY)
local position = if tostring(settings.values.watermarkCorner) == CUSTOM and saved.X >= 0 and saved.Y >= 0 then saved else Vector2.new(MARGIN, MARGIN)
local from, to = position, position
local function put(at)
position = at
holder.Position = UDim2.fromOffset(math.floor(at.X + 0.5), math.floor(at.Y + 0.5))
end
local travel = Motion.value(scope, 1, function(share)
put(from:Lerp(to, share))
end)
local function room()
local free = screen.AbsoluteSize - holder.AbsoluteSize
return Vector2.new(math.max(free.X, 0), math.max(free.Y, 0))
end
local function snap(isInstant)
local corner = tostring(settings.values.watermarkCorner)
if holder.AbsoluteSize.X <= 0 then
return
end
local free = room()
if corner == CUSTOM then
put(Vector2.new(math.clamp(position.X, 0, free.X), math.clamp(position.Y, 0, free.Y)))
return
end
local x = if string.find(corner, "Right") then free.X - MARGIN else MARGIN
local y = if string.find(corner, "Bottom") then free.Y - MARGIN else MARGIN
from, to = position, Vector2.new(x, y)
if isInstant then
Motion.set(travel, 1)
put(to)
return
end
Motion.set(travel, 0)
Motion.to(travel, 1, SNAP, "expoOut")
end
local function keep()
if not travel.isRunning then
snap(true)
end
end
Signal.connect(scope, settings.changed, function(key)
if key == "watermarkCorner" then
snap(false)
elseif key == "scale" then
task.defer(keep)
end
end)
Cleaner.add(scope, holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(keep))
Cleaner.add(scope, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(keep))
keep()
Pointer.glide(scope, handle, {
grab = function()
from, to = position, position
Motion.set(travel, 1)
Settings.set(settings, "watermarkCorner", CUSTOM)
end,
shown = function()
return position
end,
bound = function(target)
local free = room()
return Vector2.new(math.clamp(target.X, 0, free.X), math.clamp(target.Y, 0, free.Y))
end,
put = put,
drop = function(at)
Settings.set(settings, "watermarkX", math.floor(at.X + 0.5))
Settings.set(settings, "watermarkY", math.floor(at.Y + 0.5))
end,
})
end

function Watermark.new(scope, screen, services, host)
local settings, options = services.settings, services.options
local hasJoin = options.discord ~= ""
local holder = Gui.frame(screen, { Name = "Watermark", Position = UDim2.fromOffset(MARGIN, MARGIN), Size = UDim2.fromOffset(0, HEIGHT), Visible = false, ZIndex = 20 })
Cleaner.add(scope, holder)
local scale = Gui.scale(holder, settings.values.scale)
local pill = Gui.frame(holder, { Size = UDim2.fromOffset(0, HEIGHT) })
Paint.fill(scope, pill, "sheet", 0.94)
Gui.corner(pill, Tokens.radius.normal)
Paint.edge(scope, pill, "ink")
Outline.light(scope, pill, { radius = Tokens.radius.normal })
local row = Gui.frame(pill, { Size = UDim2.fromOffset(0, HEIGHT), AutomaticSize = Enum.AutomaticSize.X })
local inset = (HEIGHT - BUTTON) / 2
Gui.padding(row, 0, if hasJoin then inset else EDGE, 0, inset)
Gui.row(row, GAP).VerticalAlignment = Enum.VerticalAlignment.Center
local mark = Gui.frame(row, { Size = UDim2.fromOffset(BUTTON, BUTTON), LayoutOrder = 1 })
Bird.new(scope, mark, BUTTON - 4, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }).play()
Text.new(scope, row, options.title, Tokens.text.label, "ink", { LayoutOrder = 2 })
rule(scope, row, 3)
Text.new(scope, row, `V{options.version}`, Tokens.text.label, "ink", { LayoutOrder = 4 })
rule(scope, row, 5)
local fps = reading(scope, row, "FPS", 6)
rule(scope, row, 7)
local ping = reading(scope, row, "ms", 8)
rule(scope, row, 9)
local clock = Text.new(scope, row, "", Tokens.text.label, "dim", { LayoutOrder = 10 })
if hasJoin then
join(scope, row, host, 11)
end
local function fit()
local width = row.AbsoluteSize.X / Gui.scaleOf(row)
if math.abs(width - pill.Size.X.Offset) > TOLERANCE then
pill.Size = UDim2.fromOffset(width, HEIGHT)
holder.Size = pill.Size
end
end
Cleaner.add(scope, row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
fit()
move(scope, screen, holder, pill, settings)
local frames, last, due = 0, os.clock(), FIRST_SAMPLE
Shown.loop(scope, pill, function(now)
frames += 1
if now - last >= due then
fps(math.floor(frames / (now - last) + 0.5))
ping(Live.ping())
clock.Text = os.date("%H:%M")
frames, last, due = 0, now, Live.every
end
end)
local show = Reveal.new(scope, holder, pill)
local share = Motion.value(scope, 0, function(value)
show(math.clamp(value, 0, 1), FROM_SCALE + (1 - FROM_SCALE) * value)
end)
local function sync()
if settings.values.watermark then
holder.Visible = true
Motion.to(share, 1, Tokens.time.dialogIn, "expoOut")
else
Motion.to(share, 0, Tokens.time.dialogOut, "powerIn", nil, function()
holder.Visible = settings.values.watermark
end)
end
end
Signal.connect(scope, settings.changed, function(key)
if key == "watermark" then
sync()
elseif key == "scale" then
scale.Scale = settings.values.scale
end
end)
sync()
return {
hide = function()
Motion.to(share, 0, Tokens.time.dialogOut, "powerIn")
end,
}
end
return table.freeze(Watermark)
end
modules["frontend/window/grip"] = function(...)
local import = ...
local Pointer = import("backend/pointer")
local Gui = import("shared/gui")
local Hover = import("frontend/hover")
local Icons = import("frontend/icons")
local REACH = 28
local ICON, INSET = 15, 13
local REST, LIT = 0.55, 0.1
local MOST = Vector2.new(1400, 1000)
local LAYER = 8

local Grip = {}
function Grip.new(scope, parent, options)
local grip = Gui.button(parent, { Name = "Grip", AnchorPoint = Vector2.one, Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(REACH, REACH), ZIndex = LAYER, Selectable = false })
local icon = Icons.new(scope, grip, "resize", "dim", ICON, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(REACH - INSET, REACH - INSET) })
Hover.driven(scope, grip, function(share, palette)
icon.ImageColor3 = palette.dim:Lerp(palette.ink, share)
icon.ImageTransparency = REST - (REST - LIT) * share
end)
Pointer.drag(scope, grip, function(_start)
local from = options.size()
local scale = Gui.scaleOf(grip)
return function(offset)
local wanted = from + offset / scale
options.resize(Vector2.new(math.floor(math.clamp(wanted.X, options.least.X, MOST.X)), math.floor(math.clamp(wanted.Y, options.least.Y, MOST.Y))))
end, nil
end)
end
return table.freeze(Grip)
end
modules["frontend/window"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local GameBlock = import("backend/gameblock")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Background = import("frontend/background")
local Outline = import("frontend/outline")
local Glass = import("frontend/glass")
local Paint = import("frontend/paint")
local Presence = import("frontend/presence")
local Soft = import("frontend/soft")
local Text = import("frontend/text")
local Placement = import("frontend/window/placement")
local Grip = import("frontend/window/grip")














local TESTER_TAG = "__OkloTesterTag"
local STAMP_LAYER = 90
local STAMP_RIGHT, STAMP_BOTTOM = 26, 7
local Window = {}
local function layer(parent, name, order)
return Gui.frame(parent, { Name = name, Size = UDim2.fromScale(1, 1), ZIndex = order })
end
function Window.new(scope, services, screen)
local options = services.options
local size = Vector2.new(options.width, options.height)
local radius = Tokens.radius.window
local holder = Gui.frame(screen, { Name = "Window", Size = UDim2.fromOffset(size.X, size.Y), Visible = false })
local shadow = Soft.shadow(scope, holder)
Glass.add(scope, holder, radius)
local frame = Gui.frame(holder, { Size = UDim2.fromScale(1, 1), ZIndex = 1 })
local background = Background.new(scope, frame, services.settings, radius)
local edge = layer(frame, "Edge", 15)
Gui.corner(edge, radius)
Paint.edge(scope, edge, "ink")
local drag = Gui.button(frame, { Name = "Drag", Size = UDim2.fromScale(1, 1), ZIndex = 1, Selectable = false })
local body = layer(frame, "Body", 2)
local flyout = layer(frame, "Flyout", 14)
local modal = layer(frame, "Modal", 12)
Outline.light(scope, frame, { radius = radius })
local tag = (Env.globals )[TESTER_TAG]
if type(tag) == "string" and tag ~= "" then
Text.new(scope, frame, tag, { face = "display", size = 10.5 }, "pink", {
Name = "Stamp",
AnchorPoint = Vector2.one,
Position = UDim2.new(1, -STAMP_RIGHT, 1, -STAMP_BOTTOM),
TextXAlignment = Enum.TextXAlignment.Right,
TextTransparency = 0.05,
ZIndex = STAMP_LAYER,
Active = false,
})
end
GameBlock.wheel(scope, drag)
local placement = Placement.new(scope, screen, holder, services.settings, function()
return size
end)
local resized = Signal.new()
local shown = Signal.new()
local function resize(wanted)
size = wanted
holder.Size = UDim2.fromOffset(wanted.X, wanted.Y)
Signal.fire(resized, wanted)
end
placement.follow(drag)
Grip.new(scope, frame, {
size = function()
return size
end,
least = Vector2.new(math.min(520, options.width), math.min(360, options.height)),
resize = resize,
})
local presence = Presence.new(scope, holder, frame, shadow)
Cleaner.add(scope, holder)
return {
root = holder,
body = body,
flyout = flyout,
modal = modal,
background = background,
resized = resized,
shown = shown,
size = function()
return size
end,
isVisible = presence.isVisible,
setVisible = function(wanted)
placement.keep()
if presence.set(wanted) then
Signal.fire(shown, wanted)
end
end,
setWidth = function(width)
resize(Vector2.new(width, size.Y))
end,
recenter = placement.center,
}
end
return table.freeze(Window)
end
modules["frontend/window/placement"] = function(...)
local import = ...
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Motion = import("backend/motion")
local Pointer = import("backend/pointer")
local Signal = import("backend/signal")
local Gui = import("shared/gui")
local KEEP = 60
local GLIDE = 0.5
local EDGE = 16

local Placement = {}
function Placement.new(scope, screen, holder, settings, size)
local function wanted()
local viewport, own = screen.AbsoluteSize, size()
if viewport.X <= EDGE or viewport.Y <= EDGE then
return settings.values.scale
end
return math.min(settings.values.scale, (viewport.X - EDGE) / own.X, (viewport.Y - EDGE) / own.Y)
end
local scale = Gui.scale(holder, wanted())
local position = nil
local from, to = Vector2.zero, Vector2.zero
local travel = Motion.value(scope, 1, function(share)
local at = from:Lerp(to, share)
holder.Position = UDim2.fromOffset(math.floor(at.X + 0.5), math.floor(at.Y + 0.5))
end)
local function bound(target)
local viewport = screen.AbsoluteSize
local width = size().X * scale.Scale
return Vector2.new(math.clamp(target.X, KEEP - width, viewport.X - KEEP), math.clamp(target.Y, 0, viewport.Y - KEEP))
end
local function place(target, duration)
local clamped = bound(target)
position = clamped
if duration <= 0 then
from, to = clamped, clamped
Motion.set(travel, 1)
return
end
from = from:Lerp(to, travel.current)
to = clamped
Motion.set(travel, 0)
Motion.to(travel, 1, duration, "expoOut")
end
local function middle()
return (screen.AbsoluteSize - size() * scale.Scale) / 2
end
local function keep()
if not position then
local start = middle()
position, from, to = start, start, start
Motion.set(travel, 1)
end
end
local grown = Motion.value(scope, scale.Scale, function(value)
local at = position
if at then
local centre = at + size() * scale.Scale / 2
scale.Scale = value
local moved = centre - size() * value / 2
position, from, to = moved, moved, moved
Motion.set(travel, 1)
else
scale.Scale = value
end
end)
Signal.connect(scope, settings.changed, function(key)
if key == "scale" then
Motion.to(grown, wanted(), GLIDE, "expoOut")
end
end)
Cleaner.add(scope, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
if not Env.service("UserInputService"):GetFocusedTextBox() then
Motion.to(grown, wanted(), GLIDE, "expoOut")
end
if position then
place(position, GLIDE)
end
end))
return {
follow = function(handle)
Pointer.glide(scope, handle, {
grab = function()
keep()
Motion.set(travel, 1)
end,
shown = function()
return to
end,
bound = bound,
put = function(at)
position, from, to = at, at, at
holder.Position = UDim2.fromOffset(math.floor(at.X + 0.5), math.floor(at.Y + 0.5))
end,
})
end,
center = function()
keep()
place(middle(), GLIDE)
end,
keep = keep,
move = function(target)
keep()
place(target, GLIDE)
end,
}
end
return table.freeze(Placement)
end
modules["shared/base64"] = function(...)
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local PAD = 61
local band, rshift, byte, floor = bit32.band, bit32.rshift, string.byte, math.floor
local values = buffer.create(256)
buffer.fill(values, 0, 255)
for i = 1, 64 do
buffer.writeu8(values, byte(ALPHABET, i), i - 1)
end
buffer.writeu8(values, byte("-"), 62)
buffer.writeu8(values, byte("_"), 63)
local Base64 = {}
function Base64.encode(text)
local parts = table.create(floor(#text / 3) + 1)
for i = 1, #text, 3 do
local a, b, c = byte(text, i, i + 2)
local joined = a * 65536 + (b or 0) * 256 + (c or 0)
local quad = table.create(4, "=")
for place = 1, if c then 4 elseif b then 3 else 2 do
local index = band(rshift(joined, 24 - place * 6), 63) + 1
quad[place] = string.sub(ALPHABET, index, index)
end
table.insert(parts, table.concat(quad))
end
return table.concat(parts)
end
function Base64.decode(text)
local source = buffer.fromstring(text)
local out = buffer.create(floor(#text / 4) * 3 + 3)
local written, bits, held = 0, 0, 0
for i = 0, buffer.len(source) - 1 do
local code = buffer.readu8(source, i)
if code == PAD then
break
end
local value = buffer.readu8(values, code)
if value == 255 then
return nil
end
bits = bits * 64 + value
held += 6
if held >= 8 then
held -= 8
buffer.writeu8(out, written, band(rshift(bits, held), 255))
written += 1
bits = band(bits, 2 ^ held - 1)
end
end
return buffer.readstring(out, 0, written)
end
return table.freeze(Base64)
end
modules["shared/color"] = function(...)
local Color = {}
function Color.rgb(r, g, b)
return Color3.fromRGB(r, g, b)
end
function Color.lighten(color, amount)
return color:Lerp(Color3.new(1, 1, 1), amount)
end
function Color.toHex(color)
return `#{color:ToHex()}`
end
function Color.fromHex(text)
local digits = string.match(text, "^%s*#?(%x%x%x%x%x%x)%s*$")
return if digits then Color3.fromHex(digits) else nil
end
function Color.luminance(color)
return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
end
return table.freeze(Color)
end
modules["shared/gui"] = function(...)
local import = ...
local Tokens = import("shared/tokens")

local Gui = {}
local function make(class, props, parent)
local instance = (Instance.new(class)) 
for key, value in props or {} do
instance[key] = value
end
instance.Parent = parent
return instance
end
Gui.make = make
function Gui.frame(parent, props)
local frame = make("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0 })
for key, value in props or {} do
(frame )[key] = value
end
frame.Parent = parent
return frame
end
function Gui.button(parent, props)
local button = make("TextButton", { BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Selectable = false, Text = "" })
for key, value in props or {} do
(button )[key] = value
end
button.Parent = parent
return button
end
function Gui.corner(parent, radius)
return make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end
function Gui.stroke(parent, thickness)
return make("UIStroke", { Thickness = thickness or Tokens.size.stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end
function Gui.scale(parent, value)
return make("UIScale", { Scale = value or 1 }, parent)
end
function Gui.padding(parent, top, right, bottom, left)
local side = right or top
return make("UIPadding", {
PaddingTop = UDim.new(0, top),
PaddingRight = UDim.new(0, side),
PaddingBottom = UDim.new(0, bottom or top),
PaddingLeft = UDim.new(0, left or side),
}, parent)
end
function Gui.column(parent, gap, align)
return make("UIListLayout", {
Padding = UDim.new(0, gap or 0),
SortOrder = Enum.SortOrder.LayoutOrder,
HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
}, parent)
end
function Gui.row(parent, gap, align)
return make("UIListLayout", {
Padding = UDim.new(0, gap or 0),
SortOrder = Enum.SortOrder.LayoutOrder,
FillDirection = Enum.FillDirection.Horizontal,
HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
VerticalAlignment = Enum.VerticalAlignment.Center,
}, parent)
end
function Gui.stack(parent, gap, props)
local frame = Gui.frame(parent, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
for key, value in props or {} do
(frame )[key] = value
end
Gui.column(frame, gap)
return frame
end
Gui.passing = "PassingScale"
function Gui.passingOf(instance)
local total = 1
local current = instance
while current do
local scale = current:FindFirstChildOfClass("UIScale")
if scale and scale.Name == Gui.passing then
total *= scale.Scale
end
current = current.Parent
end
return total
end
function Gui.scaleOf(instance)
local total = 1
local current = instance
while current do
local scale = current:FindFirstChildOfClass("UIScale")
if scale then
total *= scale.Scale
end
current = current.Parent
end
return total
end
return table.freeze(Gui)
end
modules["shared/kinds"] = function(...)
local Kinds = {}
Kinds.controls = (table.freeze({
toggle = true,
slider = true,
dropdown = true,
segment = true,
color = true,
button = true,
input = true,
})) 
return table.freeze(Kinds)
end
modules["shared/tokens"] = function(...)
local function style(face, size)
return table.freeze({ face = face, size = size })
end
local Tokens = {}
Tokens.radius = table.freeze({ small = 6, normal = 9, large = 14, window = 18, panel = 18, round = 999 })
Tokens.alpha = table.freeze({
line = 0.1,
lineStrong = 0.2,
checkEdge = 0.3,
checkEdgeHover = 0.52,
ghost = 0.06,
ghostHover = 0.12,
tag = 0.07,
tagOn = 0.14,
field = 0.05,
fieldHover = 0.08,
thumb = 0.13,
track = 0.38,
glass = 0.72,
rowHover = 0.025,
hoverOutline = 0.6,
disabled = 0.4,
backdrop = 0.6,
shadow = 0.5,
})
Tokens.space = table.freeze({
hair = 2,
tight = 4,
snug = 6,
gap = 8,
pad = 12,
loose = 16,
wide = 20,
})
Tokens.size = table.freeze({
control = 28,
row = 40,
checkbox = 20,
icon = 15,
bar = 46,
stroke = 1,
outline = 1.5,
})
Tokens.rank = table.freeze({ page = 1, cover = 2, sheet = 3, menu = 4 })
Tokens.time = table.freeze({
press = 0.08,
fade = 0.25,
hover = 0.35,
chevron = 0.45,
thumb = 0.55,
glide = 0.5,
tick = 0.26,
tickDelay = 0.05,
arrive = 1.15,
stagger = 0.085,
leave = 0.32,
dialogIn = 0.55,
dialogOut = 0.18,
swapOut = 0.14,
swapIn = 0.45,
menu = 0.55,
menuOut = 0.28,
menuStagger = 0.035,
rowEnter = 0.8,
rowStagger = 0.06,
comet = 6,
})
Tokens.text = table.freeze({
hero = style("display", 30),
greeting = style("display", 33),
title = style("display", 24),
sheetTitle = style("display", 19),
heading = style("medium", 15),
label = style("medium", 14),
caps = style("medium", 10.5),
brand = style("medium", 14),
link = style("medium", 12.5),
card = style("display", 14),
row = style("medium", 13),
option = style("display", 13),
detail = style("medium", 11.5),
button = style("medium", 12.5),
body = style("text", 13),
note = style("text", 11.5),
small = style("text", 10.5),
tag = style("medium", 11),
figure = style("medium", 20),
page = style("medium", 28),
subtitle = style("text", 13),
section = style("display", 13.5),
part = style("display", 16),
stat = style("display", 15),
statFigure = style("display", 21.5),
caption = style("text", 11),
who = style("medium", 12.5),
role = style("display", 11),
ghost = style("medium", 12.5),
})
return table.freeze(Tokens)
end
end)()
end
return import("lib")
end
if slot and slot.touch then slot.touch() end
local okUi, loadedUi = pcall(__buildOkloUi)
if not okUi or type(loadedUi) ~= "table" then
    if slot then
        env.__OkloCard = nil
        if slot.fail then slot.fail("the interface", string.sub(tostring(if not okUi then loadedUi else "The interface failed to start."), 1, 120)) else slot.card.close() end
    end
    error(if not okUi then tostring(loadedUi) else "Oklo UI did not return a table", 0)
end
if slot then
    if slot.touch then slot.touch() end
    slot.card.progress("Loading the script", 0.75)
end
env.__OkloUI = loadedUi
task.wait()
