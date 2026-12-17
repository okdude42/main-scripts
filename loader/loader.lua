local function __buildOkloLoader()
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

modules["backend/freshstart"] = function(...)
local FreshStart = {}
function FreshStart.run() end
return table.freeze(FreshStart)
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

modules["loader/backend/actions"] = function(...)
local import = ...
local Env = import("backend/env")
local DISCORD = "https://discord.gg/oklo"
local function copy(link)
local write = Env.setClipboard
return write ~= nil and (pcall(write, link))
end
return function()
return table.freeze({
copyDiscord = function(note)
note(if copy(DISCORD) then "Link copied, paste it in your browser." else `Open {DISCORD} in your browser.`)
end,
})
end
end

modules["loader/frontend/card"] = function(...)
local import = ...
local Assets = import("backend/assets")
local ArtData = import("frontend/bird/artData")
local SoftData = import("frontend/soft/softData")
local Cleaner = import("backend/cleaner")
local Env = import("backend/env")
local Json = import("backend/json")
local Settings = import("backend/settings")
local Theme = import("backend/theme")
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Bird = import("frontend/bird")
local Outline = import("frontend/outline")
local Paint = import("frontend/paint")
local Reveal = import("frontend/reveal")
local Screen = import("frontend/screen")
local Soft = import("frontend/soft")
local Text = import("frontend/text")
local Progress = import("loader/frontend/card/progress")
local Message = import("loader/frontend/card/message")
local KeyForm = import("loader/frontend/card/keyform")
local Morph = import("loader/frontend/card/morph")
local Handover = import("loader/frontend/card/handover")
local WIDTH, HEIGHT = 300, 188
local BIRD = 58
local ABOVE_WINDOW = 9001
local VIEW_SCALE = 0.97








local Card = {}
function Card.new(title, folder)
local saved = Settings.new(folder, "", Settings.SCALE).values
local shared = Json.read("oklo scripts/ui_shared.json")
local isSilent = (type(shared) == "table" and shared.HideLoader == true) or saved.hideLoader == true
local menuScale = saved.scale
Theme.apply(saved.theme, true)
local scope = Cleaner.new()
local http = (Env.service("HttpService")) 
local screen = Screen.new(scope, http:GenerateGUID(false))
screen.DisplayOrder = ABOVE_WINDOW
local holder = Gui.frame(screen, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDTH, HEIGHT), Visible = false })
Gui.scale(holder, menuScale)
Assets.prefetch({ SoftData.shadow, ArtData.lines, ArtData.wing, ArtData.body, ArtData.xmasWing, ArtData.xmasBody }, not isSilent)
local shadow = Soft.shadow(scope, holder)
local card = Gui.frame(holder, { Size = UDim2.fromScale(1, 1), ZIndex = 1 })
Paint.fill(scope, card, "bg")
Gui.corner(card, Tokens.radius.window)
local edge = Paint.edge(scope, card, "ink")
Outline.light(scope, card, { radius = Tokens.radius.window })
local function destroy()
Cleaner.destroy(scope)
end
local morph = Morph.new(scope, holder, card, shadow, destroy)
local view = nil
local loading = nil
local reached = 0
local hold = Tokens.time.swapOut
local function leave()
local old = view
view, loading, reached = nil, nil, 0
if old then
Motion.to(old.shown, 0, Tokens.time.swapOut, "powerIn", nil, function()
Cleaner.destroy(old.scope)
end)
end
end
local function enter()
leave()
local own = Cleaner.new(scope)
local frame = Cleaner.add(own, Gui.frame(card, { Size = UDim2.fromScale(1, 1), ZIndex = 2 }))
local column = Gui.frame(frame, { Size = UDim2.fromScale(1, 1) })
Gui.column(column, Tokens.space.snug, Enum.HorizontalAlignment.Center).VerticalAlignment = Enum.VerticalAlignment.Center
local fresh = { scope = own, column = column, shown = Reveal.tween(own, frame, column, VIEW_SCALE, 0) }
view = fresh
Motion.to(fresh.shown, 1, Tokens.time.swapIn, "expoOut", hold)
return fresh
end
local parts = { scope = scope, screen = screen, holder = holder, card = card, edge = edge, shadow = shadow, morph = morph, scale = menuScale, destroy = destroy }
return {
progress = function(status, share)
if isSilent then
return
end
local running = loading
if running and share < reached then
return
end
if not running then
local fresh = enter()
local bird = Bird.new(fresh.scope, fresh.column, BIRD, { LayoutOrder = 1 })
Text.new(fresh.scope, fresh.column, title, Tokens.text.title, "ink", { LayoutOrder = 2 })
running = Progress.new(fresh.scope, fresh.column, 3)
loading = running
Cleaner.add(fresh.scope, task.delay(hold - Tokens.time.swapOut, bird.play))
hold = Tokens.time.swapOut
morph.open(Vector2.new(WIDTH, HEIGHT))
end
reached = share
local bar = running 
bar.set(status, share)
end,
show = function(content)
isSilent = false
local fresh = enter()
Message.new(fresh.scope, fresh.column, content, morph.close)
morph.open(Message.size(content))
end,
ask = function(content)
isSilent = false
local fresh = enter()
KeyForm.new(fresh.scope, fresh.column, content)
morph.open(KeyForm.size())
end,
handover = function(window, mount)
if isSilent and not holder.Visible then
if mount() ~= false then
destroy()
end
return
end
task.delay(morph.settling(), function()
if scope.closed then
return
end
leave()
Handover.run(parts, window, mount)
end)
end,
close = morph.close,
}
end
return table.freeze(Card)
end

modules["loader/frontend/card/handover"] = function(...)
local import = ...
local Motion = import("backend/motion")
local SCREEN_MARGIN = 16
local GROW = 0.7
local WINDOW_ARRIVES = 0.55
local WINDOW_SETTLED = 0.65
local UNCOVER = 0.5











local Handover = {}
local function handShadow(parts)
local shadow = parts.shadow
local start = shadow.ImageTransparency
local fade = Motion.value(parts.scope, 0, function(share)
shadow.ImageTransparency = start + (1 - start) * share
end)
Motion.to(fade, 1, WINDOW_ARRIVES, "expoOut")
end
local function uncover(parts)
local card, edge = parts.card, parts.edge
local line = edge.Transparency
local fade = Motion.value(parts.scope, 0, function(share)
card.BackgroundTransparency = share
edge.Transparency = line + (1 - line) * share
end)
Motion.to(fade, 1, UNCOVER, "sine", nil, parts.destroy)
end
local function viewportOf(screen)
local view = screen.AbsoluteSize
if view.X >= 64 and view.Y >= 64 then
return view
end
local camera = workspace.CurrentCamera
if camera and camera.ViewportSize.X >= 64 and camera.ViewportSize.Y >= 64 then
return camera.ViewportSize
end
return Vector2.new(1280, 720)
end
function Handover.run(parts, window, mount)
local view = viewportOf(parts.screen)
local room = view - Vector2.one * SCREEN_MARGIN
local fit = math.max(0.25, math.min(parts.scale, room.X / window.X, room.Y / window.Y))
local isDone = false
local function finish()
if isDone or parts.scope.closed then
return
end
isDone = true
local corner = (view - window * fit) / 2
local snap = Vector2.new(math.floor(corner.X + 0.5), math.floor(corner.Y + 0.5)) - corner
parts.holder.Position = UDim2.new(0.5, snap.X, 0.5, snap.Y)
local ok, mounted = pcall(mount)
if not ok or mounted == false then
return
end
handShadow(parts)
task.delay(WINDOW_SETTLED, uncover, parts)
task.delay(WINDOW_SETTLED + UNCOVER + 1.5, function()
if not parts.scope.closed then
parts.destroy()
end
end)
end
parts.morph.resize(window * (fit / parts.scale), GROW, finish)
task.delay(GROW + 2, finish)
end
return table.freeze(Handover)
end

modules["loader/frontend/card/keyform"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Field = import("frontend/field")
local Text = import("frontend/text")
local WIDTH = 320
local PAD = 20
local TITLE = 24
local NOTE = 36
local BUTTON = 32
local CLOSE = 24
local SPACE = 12
local KEY_LIMIT = 128
local SLOW = 0.35







local KeyForm = {}
function KeyForm.size()
return Vector2.new(WIDTH, PAD * 2 + TITLE + SPACE + NOTE + SPACE + Tokens.size.control + SPACE + BUTTON * 3 + Tokens.space.snug * 2)
end
function KeyForm.new(scope, parent, content)
local size = KeyForm.size()
local page = Gui.frame(parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size.X, size.Y) })
Gui.padding(page, PAD)
Text.new(scope, page, "Enter your key", Tokens.text.sheetTitle, "ink")
local close = Action.new(scope, page, { label = "", icon = "close", width = CLOSE, height = CLOSE })
close.root.AnchorPoint = Vector2.new(1, 0)
close.root.Position = UDim2.fromScale(1, 0)
close.root.Activated:Connect(content.cancel)
local body = Text.paragraph(scope, page, content.message, Tokens.text.body, "dim", { Position = UDim2.fromOffset(0, TITLE + SPACE) })
local fade = Motion.value(scope, 1, function(share)
body.TextTransparency = 1 - share
end)
local function note(value)
body.Text = value
Motion.set(fade, 0)
Motion.to(fade, 1, Tokens.time.swapIn, "expoOut")
end
local function patiently(message, work)
local waiting = task.delay(SLOW, note, message)
local result = work()
if coroutine.status(waiting) == "suspended" then
task.cancel(waiting)
end
return result
end
local field = Field.new(scope, page, {
width = WIDTH - PAD * 2,
placeholder = "Your key",
maxLength = KEY_LIMIT,
onCommit = function()
return true
end,
})
local top = TITLE + SPACE + NOTE + SPACE
field.root.Position = UDim2.fromOffset(0, top)
local buttons = Gui.frame(page, { Position = UDim2.fromOffset(0, top + Tokens.size.control + SPACE), Size = UDim2.new(1, 0, 0, BUTTON * 3 + Tokens.space.snug * 2) })
Gui.column(buttons, Tokens.space.snug, Enum.HorizontalAlignment.Center)
local check = Action.new(scope, buttons, { label = "Check Key", isPrimary = true, isFull = true, height = BUTTON, order = 1 })
local get = Action.new(scope, buttons, { label = "Get Key", icon = "key", isFull = true, height = BUTTON, order = 2 })
local discord = Action.new(scope, buttons, { label = "Join Discord", icon = "discord", isFull = true, height = BUTTON, order = 3 })
local isBusy = false
local function submit()
if isBusy then
return
end
isBusy = true
local problem = patiently("Checking your key...", function()
return content.submit(field.box.Text)
end)
isBusy = false
if problem and not scope.closed then
note(problem)
end
end
check.root.Activated:Connect(submit)
field.box.FocusLost:Connect(function(isEntered)
if isEntered then
submit()
end
end)
get.root.Activated:Connect(function()
patiently("Getting your link...", function()
content.getKey(note)
return nil
end)
end)
discord.root.Activated:Connect(function()
content.discord(note)
end)
end
return table.freeze(KeyForm)
end

modules["loader/frontend/card/message"] = function(...)
local import = ...
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Action = import("frontend/action")
local Bird = import("frontend/bird")
local Text = import("frontend/text")
local WIDTH = 360
local PAD = 20
local TITLE = 24
local BUTTON = 30
local LINE = 18
local SPACE = 14
local BIRD = 20


local Message = {}
function Message.size(content)
local rows = 0
for _, line in content.lines do
rows += math.max(1, math.ceil(Text.width(line, Tokens.text.body) / (WIDTH - PAD * 2)))
end
return Vector2.new(WIDTH, PAD * 2 + TITLE + SPACE + rows * LINE + SPACE + BUTTON)
end
function Message.new(scope, parent, content, close)
local size = Message.size(content)
local page = Gui.frame(parent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size.X, size.Y) })
Gui.padding(page, PAD)
Text.new(scope, page, content.title, Tokens.text.sheetTitle, "ink")
local bird = Bird.new(scope, page, BIRD, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0) })
bird.play()
local body = Text.paragraph(scope, page, table.concat(content.lines, "\n"), Tokens.text.body, "dim", { Position = UDim2.fromOffset(0, TITLE + SPACE) })
local function note(value)
body.Text = value
end
local row = Gui.frame(page, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, BUTTON) })
Gui.row(row, Tokens.space.snug, Enum.HorizontalAlignment.Right)
for i, button in content.buttons do
local action = Action.new(scope, row, { label = button.text, isPrimary = button.isPrimary, height = BUTTON, order = -i })
action.root.Activated:Connect(function()
local run = button.onClick
if run then
run(note)
else
close()
end
end)
end
end
return table.freeze(Message)
end

modules["loader/frontend/card/morph"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Tokens = import("shared/tokens")
local Presence = import("frontend/presence")
local Reveal = import("frontend/reveal")
local ENTRANCE = 0.6
local GONE = 0.4
local LEAVE_SCALE = 0.94







local Morph = {}
function Morph.new(scope, holder, card, shadow, destroy)
local presence = nil
local openedAt = nil
local isAdopted = false
local from, to = Vector2.zero, Vector2.zero
local tween = Motion.value(scope, 1, function(share)
local size = from:Lerp(to, share)
holder.Size = UDim2.fromOffset(math.floor(size.X + 0.5), math.floor(size.Y + 0.5))
end)
local function settling()
local since = openedAt
return if since then math.max(0, ENTRANCE - (os.clock() - since)) else 0
end
local function resize(size, duration, done)
local waitFor = settling()
if isAdopted and not openedAt then
openedAt = os.clock()
end
from = from:Lerp(to, tween.current)
to = size
Motion.set(tween, 0)
Motion.to(tween, 1, duration, "flow", waitFor, done)
end
return {
open = function(size)
if presence or isAdopted then
if to == size then
return
end
resize(size, Tokens.time.glide)
return
end
from, to = size, size
holder.Size = UDim2.fromOffset(size.X, size.Y)
openedAt = os.clock()
local fresh = Presence.new(scope, holder, card, shadow)
presence = fresh
fresh.set(true)
end,
adopt = function(size)
isAdopted = true
openedAt = nil
from, to = size, size
holder.Size = UDim2.fromOffset(size.X, size.Y)
shadow.ImageTransparency = 1 - Tokens.alpha.shadow
holder.Visible = true
end,
resize = resize,
settling = settling,
close = function()
local opened = presence
if opened then
opened.set(false)
elseif isAdopted then
local leave = Reveal.tween(scope, holder, card, LEAVE_SCALE, 1)
Motion.to(leave, 0, Tokens.time.dialogOut, "powerIn")
shadow.ImageTransparency = 1
end
task.delay(GONE, destroy)
end,
}
end
return table.freeze(Morph)
end

modules["loader/frontend/card/progress"] = function(...)
local import = ...
local Motion = import("backend/motion")
local Gui = import("shared/gui")
local Tokens = import("shared/tokens")
local Paint = import("frontend/paint")
local Text = import("frontend/text")
local BAR = 3
local SIDE = 44
local FILL_TIME = 0.8
local STATUS_RISE = 6

local Progress = {}
function Progress.new(scope, parent, order)
local line = Gui.frame(parent, { Size = UDim2.new(1, 0, 0, 18), LayoutOrder = order })
local status = Text.new(scope, line, "", Tokens.text.note, "dim", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
local arrive = Motion.value(scope, 1, function(share)
status.TextTransparency = 1 - share
status.Position = UDim2.new(0.5, 0, 0, math.floor(STATUS_RISE * (1 - share) + 0.5))
end)
local track = Gui.frame(parent, { Size = UDim2.new(1, -SIDE * 2, 0, BAR), LayoutOrder = order + 1 })
Paint.fill(scope, track, "ink", Tokens.alpha.tag)
Gui.corner(track, Tokens.radius.round)
local fill = Gui.frame(track, { Size = UDim2.fromScale(0, 1) })
Paint.fill(scope, fill, "pink")
Gui.corner(fill, Tokens.radius.round)
local grow = Motion.value(scope, 0, function(share)
fill.Size = UDim2.fromScale(share, 1)
end)
return {
set = function(wanted, share)
if status.Text ~= wanted then
status.Text = wanted
Motion.set(arrive, 0)
Motion.to(arrive, 1, Tokens.time.swapIn, "expoOut")
end
Motion.to(grow, math.clamp(share, 0, 1), FILL_TIME, "expoOut")
end,
}
end
return table.freeze(Progress)
end

modules["loader/frontend/screens"] = function(...)



local CLOSE = table.freeze({ text = "Close", isPrimary = true })
local Screens = {}
local function plain(title, lines)
return { title = title, lines = lines, buttons = { CLOSE } }
end
function Screens.unsupported(actions)
return {
title = "Not supported",
lines = { "Your executor cannot run this script." },
buttons = { { text = "Copy Discord", isPrimary = true, onClick = actions.copyDiscord }, { text = "Close" } },
}
end
function Screens.download(what, reason)
return plain("Download failed", { `Could not download {what}.`, reason })
end
return table.freeze(Screens)
end

modules["loader/main"] = function(...)
local import = ...
local FreshStart = import("backend/freshstart")
local Card = import("loader/frontend/card")
local Screens = import("loader/frontend/screens")
local Actions = import("loader/backend/actions")
FreshStart.run()
return table.freeze({ card = Card.new, screens = Screens, actions = Actions })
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
return import("loader/main")
end
local Loader = __buildOkloLoader()
local function __okloLaunch()
local BASE = "https://luaprot.net/api/v3/loaders/get/"
local UI_URL = "https://raw.githubusercontent.com/okdude42/main-scripts/main/ui/oklo-ui-787d0ec01244ec44.lua"
local UI_BACKUP = BASE .. "06608048062017715418"
local GAMES = {
    [7529591378] = { id = "37214859717353168177", name = "Practical Basketball" },
    [73754455] = { id = "01503705849762676832", name = "SAKTK51" },
    [4154513353] = { id = "62381562990269279925", name = "Booga Utilities" },
}
local FALLBACK = { id = "40947753822357598545", name = "Hitbox Expander" }
local REPEAT = 3
local STALL = 60
local AUTO_CLOSE = 3.5

local env = if getgenv then getgenv() else _G
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local found = GAMES[game.GameId] or FALLBACK
local link = BASE .. found.id
local key = env.lp_key or lp_key

local old = env.__OkloCard
if old and os.clock() - old.started < REPEAT then
    return
end
if old then
    env.__OkloCard = nil
    pcall(old.card.close)
end

local function loadInterface()
    if type(env.__OkloUI) == "table" then
        return
    end
    env.__OkloUIPending = os.clock()
    local got, source = pcall(function()
        return game:HttpGet(UI_URL)
    end)
    local run = if got and #source > 1000 then loadstring(source) else nil
    if run then
        pcall(run)
        env.__OkloUIPending = nil
        return
    end
    env.__OkloUIPending = os.clock()
    loadstring(game:HttpGet(UI_BACKUP))()
end

local actions = Loader.actions()
local screens = Loader.screens
local shown = Loader.card("Oklo Scripts", "oklo scripts/loader")
local slot

local function fail(what, reason)
    if env.__OkloCard == slot then
        env.__OkloCard = nil
    end
    shown.show(screens.download(what, reason))
    task.delay(AUTO_CLOSE, function()
        pcall(shown.close)
    end)
end

slot = {
    card = shown,
    key = key,
    started = os.clock(),
    touched = os.clock(),
    touch = function()
        slot.touched = os.clock()
    end,
    fail = fail,
    unsupported = function()
        return screens.unsupported(actions)
    end,
}
env.__OkloCard = slot

env.LP_CUSTOM_LOADER = function(stepOrTime)
    if env.__OkloCard == slot then
        slot.touch()
        if stepOrTime == 1 then
            shown.progress("Checking access", 0.5)
        elseif stepOrTime == 2 then
            shown.progress("Connecting to server", 0.6)
        else
            shown.progress(`Loading {found.name}`, 0.7)
        end
    end
end

local reload = {
    "if not game:IsLoaded() then game.Loaded:Wait() end",
    "task.wait(1)",
    string.format("loadstring(game:HttpGet(%q))()", "https://raw.githubusercontent.com/okdude42/main-scripts/main/loader/loader.lua"),
}
if type(key) == "string" and key ~= "" then
    table.insert(reload, 1, string.format("lp_key = %q getgenv().lp_key = lp_key", key))
end
env.__OkloReload = table.concat(reload, "\n")
local runKey = key
if type(runKey) == "string" and runKey ~= "" then
    lp_key = runKey
    env.lp_key = runKey
end

shown.progress(`Downloading {found.name}`, 0.4)
task.spawn(function()
    while env.__OkloCard == slot do
        if os.clock() - slot.touched >= STALL then
            fail(found.name, "Timed out waiting for the server. Closing automatically...")
            return
        end
        task.wait(0.5)
    end
end)

task.spawn(loadInterface)
local ok, problem = pcall(function()
    local src = game:HttpGet(link)
    if type(runKey) == "string" and runKey ~= "" then
        src = string.format("lp_key = %q\n", runKey) .. src
    end
    assert(loadstring(src))()
end)
if not ok and env.__OkloCard == slot then
    fail(found.name, string.sub(tostring(problem), 1, 120))
end
end
__okloLaunch()
