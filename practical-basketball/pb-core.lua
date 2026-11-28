local modules = {}
local loaded = {}
local function import(name)
    local cached = loaded[name]
    if cached ~= nil then
        return cached
    end
    local build = modules[name]
    if not build then
        error("module is missing: " .. tostring(name))
    end
    local value = build(import)
    loaded[name] = value
    return value
end
modules["aero"] = function(...)

local import: (string) -> any = ...
local Env: typeof(require("./env")) = import("env")

local Aero = {}

type Map = { [string]: any }

local NAME = "__PBInputWrap"
local VERSION = 1
local WRAP = { "Shoot", "Sprint", "Steal", "Pass", "Dribble", "Jump", "Clutch", "HoldG" }
local CANDIDATES = { "Meter", "Gui", "Player", "UserInput", "Replication", "Team" }
local GC_CHUNK = 4000

local players: any = game:GetService("Players")

local function inputOf(services: any): any?
    if type(services) ~= "table" then
        return nil
    end
    local input = rawget(services, "InputService")
    if type(input) ~= "table" then
        return nil
    end
    local shoot = rawget(input, "Shoot")
    if type(shoot) ~= "table" or type(rawget(shoot, "Fire")) ~= "function" then
        return nil
    end
    return input
end

local function servicesOf(value: any): any?
    return value.Services
end

local function load(module: any): (boolean, any)
    local ok, value = pcall(require, module)
    if ok and type(value) == "table" then
        return ok, value
    end
    local set, get = Env.setidentity, Env.getidentity
    if not set then
        return ok, value
    end
    local before: any = nil
    if get then
        local read, level = pcall(get)
        before = if read then level else nil
    end
    pcall(set, 2)
    local again, result = pcall(require, module)
    pcall(set, if type(before) == "number" then before else 8)
    return again, result
end
Aero.load = load

local function fromModule(module: any): any?
    if typeof(module) ~= "Instance" or not module:IsA("ModuleScript") then
        return nil
    end
    local ok, value = load(module)
    if not ok or type(value) ~= "table" then
        return nil
    end
    local got, services = pcall(servicesOf, value)
    return if got then inputOf(services) else nil
end

local function controllers(): { any }
    local list = {}
    local player = players.LocalPlayer
    local scripts = if player then player:FindFirstChild("PlayerScripts") else nil
    local root = if scripts then scripts:FindFirstChild("Aero") else nil
    local folder = if root then root:FindFirstChild("Controllers") else nil
    if folder then
        for _, name in CANDIDATES do
            local child = folder:FindFirstChild(name)
            if child then
                table.insert(list, child)
            end
        end
    end
    local modules = if root then root:FindFirstChild("Modules") else nil
    local components = if modules then modules:FindFirstChild("Components") else nil
    local input = if components then components:FindFirstChild("Input") else nil
    if input then
        for _, name in { "Keyboard", "Gamepad", "Mobile" } do
            local child = input:FindFirstChild(name)
            if child then
                table.insert(list, child)
            end
        end
    end
    return list
end

local function fromGc(): any?
    local filter = Env.filtergc
    if filter then
        local ok, found = pcall(filter, "table", { Keys = { "InputService", "GameplayService" } }, true)
        if ok then
            return inputOf(found)
        end
        return nil
    end
    local walk = Env.getgc
    if not walk then
        return nil
    end
    local ok, list = pcall(walk, true)
    if not ok or type(list) ~= "table" then
        return nil
    end
    for index, value in list do
        if type(value) == "table" then
            local found = inputOf(value)
            if found then
                return found
            end
        end
        if index % GC_CHUNK == 0 then
            task.wait()
        end
    end
    return nil
end

function Aero.find(light: boolean?): any?
    local existing = Env.get(NAME)
    if type(existing) == "table" and existing.Version == VERSION and type(existing.Input) == "table" then
        return existing.Input
    end
    for _, module in controllers() do
        local input = fromModule(module)
        if input then
            return input
        end
    end
    if light then
        return nil
    end
    return fromGc()
end

function Aero.install(handler: (string, ...any) -> boolean, light: boolean?): (Map?, string?)
    local input = Aero.find(light)
    if not input then
        return nil, "unsupported"
    end
    local existing = Env.get(NAME)
    local reuse = type(existing) == "table" and existing.Version == VERSION and existing.Input == input
    if reuse then
        for name, wrapper in existing.Wrappers do
            local signal = rawget(input, name)
            if type(signal) ~= "table" or rawget(signal, "Fire") ~= wrapper then
                reuse = false
            end
        end
    end
    if type(existing) == "table" and not reuse then
        existing.Off = true
        existing.Handler = nil
    end
    local state: Map = if reuse then existing else { Version = VERSION, Input = input, Originals = {}, Wrappers = {} }
    state.Handler = handler
    state.Off = nil
    for _, name in WRAP do
        local signal = rawget(input, name)
        local current = if type(signal) == "table" then rawget(signal, "Fire") else nil
        if type(current) == "function" and current ~= state.Wrappers[name] then
            local original = current
            local function wrapper(self: any, ...: any): ...any
                if not state.Off then
                    local handle = state.Handler
                    if handle then
                        local ok, hold = pcall(handle, name, ...)
                        if ok and hold == true then
                            return
                        end
                    end
                end
                return original(self, ...)
            end
            state.Originals[name] = original
            state.Wrappers[name] = wrapper
            rawset(signal, "Fire", wrapper)
        end
    end
    Env.set(NAME, state)
    return state, nil
end

function Aero.intact(): boolean
    local state = Env.get(NAME)
    if type(state) ~= "table" or state.Off or type(state.Input) ~= "table" then
        return false
    end
    local signal = rawget(state.Input, "Shoot")
    return type(signal) == "table" and rawget(signal, "Fire") == state.Wrappers.Shoot
end

function Aero.remove()
    local state = Env.get(NAME)
    if type(state) ~= "table" or state.Version ~= VERSION then
        return
    end
    state.Off = true
    state.Handler = nil
    local input = state.Input
    local clean = true
    for name, wrapper in state.Wrappers do
        local signal = if type(input) == "table" then rawget(input, name) else nil
        if type(signal) == "table" then
            if rawget(signal, "Fire") == wrapper then
                rawset(signal, "Fire", state.Originals[name])
            else
                clean = false
            end
        end
    end
    if clean then
        Env.set(NAME, nil)
    end
end

return Aero
end
modules["autoblock"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Drive: typeof(require("./drive")) = import("drive")

local AutoBlock = {}
AutoBlock.__index = AutoBlock

type Map = { [string]: any }

local COOLDOWN = 0.9
local LEAD = 0.65
local HANDS_TIME = 0.5
local HANDS_UP = { Shoot = true, Input = "E", UseSpace = true }
local HANDS_DOWN = { Shoot = false, Input = "E", UseSpace = true }
local COAST = 0.35
local SETTLE = 0.15
local TOO_LATE = 0.15
local PAST = -0.1
local RELEASE = 0.65
local FINISH_RELEASE = 0.86
local FAKE_HOLD = 0.3
local FLIP_WINDOW = 0.6
local LIFT = 0.8
local BALL_REACH = 5
local MAX_HEIGHT = 6
local REACH = 4
local LEAN = 0
local FINISH_LEAN = 3
local FRONT = 1
local CONE = 1.5
local CONTACT = 1.8
local CLOSE = 0.6
local CLOSE_BY = 0.4
local BACKING = -0.5
local STEP_MAX = 6
local STEP_FRONT = 2.5
local STEP_LAG = 0.12
local STEP_LATE = 0.08
local STEP_MARGIN = 0.75
local STEP_SPEED = 12
local LEARN_KEEP = 8
local LEARN_MIN = 0.1
local LEARN_MAX = 1.6
local FORESEE = 0.6
local OUTCOME = 1.6

local SHOTS: { [string]: boolean } = {
    Shooting = true, MovingShot = true, FadeAway = true, Floater = true, PostFade = true, PostHook = true, CloseShot = true,
}
local FINISHES: { [string]: boolean } = { Layup = true, ContactLayup = true, ClutchLayup = true, Dunking = true }
local DRIFTS: { [string]: boolean } = { MovingShot = true, FadeAway = true, PostFade = true, Floater = true }

local clips: any = game:GetService("AnimationClipProvider")
local marks: { [string]: number | boolean } = {}

local function fetchMark(id: string)
    local ok, clip = pcall(function()
        return clips:GetAnimationClipAsync(id)
    end)
    if not ok or not clip or not clip:IsA("KeyframeSequence") then
        return
    end
    for _, frame in clip:GetKeyframes() do
        for _, mark in frame:GetMarkers() do
            if mark.Name == "Release" then
                marks[id] = frame.Time
                return
            end
        end
    end
end

local function untilRelease(character: any): number?
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
    if not animator then
        return nil
    end
    local best: number? = nil
    for _, track in animator:GetPlayingAnimationTracks() do
        local animation = track.Animation
        if animation then
            local id = animation.AnimationId
            if marks[id] == nil then
                marks[id] = false
                task.spawn(fetchMark, id)
            end
            local mark = marks[id]
            if type(mark) == "number" and track.Speed > 0.05 then
                local left = (mark - track.TimePosition) / track.Speed
                if left >= PAST and (not best or left > best) then
                    best = left
                end
            end
        end
    end
    return best
end

function AutoBlock.new(read: (string) -> any): any
    return setmetatable({
        Read = read,
        Last = -math.huge,
        State = {} :: { [any]: Map },
        Spare = {} :: { [any]: Map },
        Learned = {} :: { [string]: { number } },
        Habits = setmetatable({}, { __mode = "k" }) :: any,
        Stepping = false,
        Stats = { Jumps = 0, Blocked = 0, Steps = 0, Learned = 0, Last = "" },
        Watch = nil :: Map?,
    }, AutoBlock)
end

function AutoBlock.reach(): number
    return REACH
end

local function jump(remote: any)
    local shoot = Court.input("Shoot")
    if shoot then
        Court.send(shoot, HANDS_UP)
        task.delay(HANDS_TIME, function()
            Court.send(shoot, HANDS_DOWN)
        end)
    end
    local copied = Court.copied("Jump")
    if type(copied) == "table" then
        Court.send(remote, table.unpack(copied, 1, copied.n or #copied))
    else
        Court.send(remote)
    end
end

local function metered(character: any, root: any): boolean
    for _, holder in { character, root, character:FindFirstChild("Head") } do
        if holder then
            for _, child in holder:GetChildren() do
                if child:IsA("BillboardGui") and child.Enabled and string.sub(child.Name, -5) == "Meter" and child:GetAttribute("Active") ~= false then
                    return true
                end
            end
        end
    end
    return false
end

local function median(list: { number }): number
    local sorted = table.clone(list)
    table.sort(sorted)
    local size = #sorted
    if size % 2 == 1 then
        return sorted[(size + 1) // 2]
    end
    return (sorted[size // 2] + sorted[size // 2 + 1]) * 0.5
end

local function remember(list: { number }, value: number)
    table.insert(list, value)
    if #list > LEARN_KEEP then
        table.remove(list, 1)
    end
end

local function keyOf(kind: string, character: any): string
    local speed = character:GetAttribute("ShotSpeed")
    return kind .. "|" .. (if type(speed) == "number" then string.format("%.2f", speed) else "?")
end

local function defaultRelease(kind: string, character: any): number
    if FINISHES[kind] then
        return FINISH_RELEASE
    end
    local speed = character:GetAttribute("ShotSpeed")
    return if type(speed) == "number" and speed > 1.5 then RELEASE * 1.35 / speed else RELEASE
end

function AutoBlock.release(self: any, kind: string, character: any): number
    local key = keyOf(kind, character)
    local habit = self.Habits[character]
    local own = habit and habit[key]
    if own and #own >= 2 then
        return median(own)
    end
    local shared = self.Learned[key]
    if shared and #shared >= 3 then
        return median(shared)
    end
    return defaultRelease(kind, character)
end

function AutoBlock.learn(self: any, kind: string, character: any, span: number)
    if span < LEARN_MIN or span > LEARN_MAX then
        return
    end
    local key = keyOf(kind, character)
    local habit = self.Habits[character]
    if not habit then
        habit = {}
        self.Habits[character] = habit
    end
    local own = habit[key]
    if not own then
        own = {}
        habit[key] = own
    end
    remember(own, span)
    local shared = self.Learned[key]
    if not shared then
        shared = {}
        self.Learned[key] = shared
    end
    remember(shared, span)
    self.Stats.Learned += 1
end

local function rimFor(character: any, there: Vector3): any?
    local goal = Court.goal(character)
    if goal then
        return goal
    end
    local _, rim = Court.rimDistance(there)
    return rim
end

local function gapAt(here: Vector3, there: Vector3, rim: any?, lean: number): (number, number)
    local offset = Court.flat(here - there)
    local direction = if rim then Court.flat(rim.Position - there) else Vector3.zero
    if direction.Magnitude < 0.1 then
        return offset.Magnitude, 0
    end
    direction = direction.Unit
    local along = offset:Dot(direction)
    return (offset - direction * math.clamp(along, 0, lean)).Magnitude, along
end

local function fits(here: Vector3, there: Vector3, rim: any?, finish: boolean, reach: number?): boolean
    if math.abs(there.Y - here.Y) > MAX_HEIGHT then
        return false
    end
    local gap, along = gapAt(here, there, rim, if finish then FINISH_LEAN else LEAN)
    if rim then
        local offset = Court.flat(here - there)
        local side = math.sqrt(math.max(offset:Dot(offset) - along * along, 0))
        if along < FRONT or side > along * CONE then
            return false
        end
    end
    return gap <= (reach or REACH)
end

local function ahead(root: any, span: number, seen: Vector3?): Vector3
    local motion = Court.flat(seen or root.AssemblyLinearVelocity)
    if motion.Magnitude > 30 then
        motion = Vector3.zero
    end
    return root.Position + motion * math.clamp(span, 0, FORESEE)
end

function AutoBlock.stopStep(self: any)
    if self.Stepping then
        self.Stepping = false
        Drive.clear("Block")
    end
end

function AutoBlock.outcome(self: any, now: number)
    local watch = self.Watch
    if not watch then
        return
    end
    if now - watch.At > OUTCOME then
        self.Watch = nil
        return
    end
    local ball = Court.ball()
    if ball and ball:GetAttribute("Blocked") then
        self.Stats.Blocked += 1
        self.Stats.Last = string.format("blocked %s gap %.1f", tostring(watch.Kind), watch.Gap)
        self.Watch = nil
    end
end

function AutoBlock.step(self: any, now: number)
    local read = self.Read
    local state: { [any]: Map } = self.State
    local spare: { [any]: Map } = self.Spare
    if read("AutoBlock") ~= true or not Court.Mine then
        if next(state) ~= nil then
            table.clear(state)
        end
        self:stopStep()
        return
    end
    self:outcome(now)
    local mine = Court.Mine
    local root = Court.Root
    local action = Court.Action
    local ready = root ~= nil and not Court.HasBall and (action == "" or action == nil) and Court.free(mine)
        and not Court.Forced and not Court.HandsOff and not Court.Dead and not Court.Stopped and now - self.Last >= COOLDOWN
    local extra = (read("BlockDelay") or 0) / 1000
    local readFakes = read("ReadFakes") == true
    local stepOn = read("BlockStep") == true
    local ping = Court.Ping
    local chars, roots, foe, carry = Court.Chars, Court.Roots, Court.Foe, Court.Carry
    local best: Map? = nil
    for index = 1, Court.Count do
        if foe[index] then
            local character = chars[index]
            local theirs = roots[index]
            local entry = state[character]
            if not entry then
                entry = {}
            end
            spare[character] = entry
            local released = character:GetAttribute("ReleasedShot")
            if entry.Released == true and released == false then
                entry.FlipAt = now
            end
            local kind = character:GetAttribute("Action")
            local shot = type(kind) == "string" and (SHOTS[kind] or FINISHES[kind])
            if shot and entry.Start ~= nil and entry.Released == false and released == true and not entry.Logged then
                entry.Logged = true
                self:learn(kind, character, now - entry.Start)
            end
            entry.Released = released
            if not shot then
                entry.Start = nil
                entry.Kind = nil
                local height = theirs.Position.Y
                if entry.Floor == nil or height - entry.Floor < LIFT then
                    entry.Floor = height
                else
                    entry.Floor += (height - entry.Floor) * 0.02
                end
            else
                if entry.Start == nil or entry.Kind ~= kind then
                    entry.Start = now
                    entry.Kind = kind
                    entry.Done = false
                    entry.SawFalse = false
                    entry.Logged = false
                    entry.Release = self:release(kind, character)
                end
                if released == false then
                    entry.SawFalse = true
                end
                if released == true and entry.SawFalse then
                    entry.Done = true
                end
                if ready and not entry.Done and (carry[index] or Court.ballNear(theirs.Position, BALL_REACH) == true) then
                    local finish = FINISHES[kind] == true
                    local elapsed = now - entry.Start
                    local release = entry.Release
                    local remaining = untilRelease(character) or release - elapsed
                    local lead = LEAD + ping - extra
                    local flip = entry.FlipAt
                    local fresh = released == false and flip ~= nil and flip >= entry.Start - FLIP_WINDOW
                    local confirmed = finish or fresh or metered(character, theirs)
                    local live = true
                    if not confirmed and readFakes then
                        local floor = entry.Floor
                        local up = floor ~= nil and theirs.Position.Y - floor > LIFT
                        live = elapsed >= FAKE_HOLD and up
                    end
                    local left = math.max(remaining, 0)
                    local horizon = if finish then math.min(left, COAST) elseif DRIFTS[kind] then math.min(left, SETTLE) else 0
                    local there = ahead(theirs, horizon, Court.Motion[index])
                    local rim = rimFor(character, there)
                    local inReach = fits(root.Position, there, rim, finish) and fits(root.Position, theirs.Position, rim, finish)
                    local settled = fits(root.Position, there, rim, finish, REACH - STEP_MARGIN)
                    local late = released == true
                    local timed = remaining <= lead and remaining >= math.min(TOO_LATE, lead)
                    local score = left
                    if not best or score < best.Score then
                        best = {
                            Score = score, Entry = entry, Character = character, Theirs = theirs, Kind = kind, Finish = finish,
                            Go = live and not late and timed, Remaining = remaining, Live = live, Late = late, Fits = inReach, Settled = settled,
                            Left = math.max(remaining - lead, 0), There = there, Rim = rim,
                        }
                    end
                end
            end
        end
    end
    table.clear(state)
    self.State = spare
    self.Spare = state
    if not best or not root then
        self:stopStep()
        return
    end
    local pick: Map = best
    if pick.Go and pick.Fits then
        if stepOn and not pick.Finish and pick.Remaining > CLOSE_BY and not Court.steering(mine) then
            local there: Vector3 = pick.There
            local front = if pick.Rim then Court.flat(pick.Rim.Position - there) else Court.flat(root.Position - there)
            front = if front.Magnitude > 0.1 then front.Unit else Vector3.zero
            local spot = Vector3.new(there.X, root.Position.Y, there.Z) + front * CONTACT
            local toward = Court.flat(there - root.Position)
            local part = Court.proxy()
            local motion = Court.flat(if part then (part :: any).AssemblyLinearVelocity else root.AssemblyLinearVelocity)
            local closing = if toward.Magnitude > 0.1 then motion:Dot(toward.Unit) else 0
            if Court.flat(spot - root.Position).Magnitude > CLOSE or closing < BACKING then
                if not self.Stepping then
                    self.Stats.Steps += 1
                end
                self.Stepping = true
                Drive.set("Block", spot, tonumber(mine:GetAttribute("WalkSpeed")) or STEP_SPEED, false, false)
                return
            end
        end
        local remote = Court.input("Jump")
        if remote then
            self.Last = now
            pick.Entry.Done = true
            self:stopStep()
            jump(remote)
            local gap = gapAt(root.Position, pick.Theirs.Position, pick.Rim, LEAN)
            self.Stats.Jumps += 1
            self.Stats.Last = string.format("jump %s gap %.1f", tostring(pick.Kind), gap)
            self.Watch = { At = now, Kind = pick.Kind, Gap = gap }
        end
        return
    end
    if not stepOn or pick.Finish or pick.Late or not pick.Live or pick.Settled or Court.steering(mine) then
        self:stopStep()
        return
    end
    local there: Vector3 = pick.There
    local rim = pick.Rim
    local front = if rim then Court.flat(rim.Position - there) else Court.flat(root.Position - there)
    front = if front.Magnitude > 0.1 then front.Unit else Vector3.zero
    if Court.flat(root.Position - there):Dot(front) < 0 then
        self:stopStep()
        return
    end
    local target = Vector3.new(there.X, root.Position.Y, there.Z) + front * STEP_FRONT
    local walk = tonumber(mine:GetAttribute("WalkSpeed")) or STEP_SPEED
    local need = Court.flat(target - root.Position).Magnitude - (REACH - STEP_FRONT)
    local time = pick.Left + STEP_LATE - STEP_LAG
    if need > STEP_MAX or time <= 0 or need > walk * time then
        self:stopStep()
        return
    end
    if not self.Stepping then
        self.Stats.Steps += 1
    end
    self.Stepping = true
    Drive.set("Block", target, walk, false, false)
end

return AutoBlock
end
modules["autodribble"] = function(...)

local import: (string) -> any = ...
local Config: typeof(require("./config")) = import("config")
local Court: typeof(require("./court")) = import("court")
local Env: typeof(require("./env")) = import("env")

local AutoDribble = {}
AutoDribble.__index = AutoDribble

type Map = { [string]: any }

local COOLDOWN_MIN = 0.45
local COOLDOWN_MAX = 0.8
local REACT_MIN = 0.06
local REACT_MAX = 0.14
local RIM_CLEAR = 24

local random = Random.new()

local FORMS: { (any) -> ...any } = {
    function(context: any): ...any
        return context.Key, context.Sprint, context.Heading
    end,
    function(_: any): ...any
        return "H"
    end,
    function(_: any): ...any
        return { Input = "H" }
    end,
}

local function moved(context: Map): boolean
    local mine = context.Mine
    if mine.Parent == nil then
        return false
    end
    local action = mine:GetAttribute("Action")
    return mine:GetAttribute("LastDribblePackage") ~= context.Before or (action ~= "" and action ~= "Dribbling" and action ~= nil)
end

function AutoDribble.new(read: (string) -> any): any
    return setmetatable({ Read = read, Last = -math.huge, Wait = COOLDOWN_MIN, Since = nil :: number?, React = REACT_MIN, Move = nil :: string?, Picks = {} :: { string }, Keys = {} :: { string }, Context = {} :: Map }, AutoDribble)
end

function AutoDribble.step(self: any, now: number)
    local read = self.Read
    local mine, root = Court.Mine, Court.Root
    if read("AutoDribble") ~= true or read("DribbleCombo") == true or not mine or not root or not Court.HasBall then
        self.Since = nil
        return
    end
    local here: Vector3 = root.Position
    local rimDistance = Court.rimDistance(here)
    if (rimDistance and rimDistance < RIM_CLEAR) or Court.nearestFoe(here) > (read("DribbleRange") or 7) then
        self.Since = nil
        return
    end
    if not self.Since then
        self.Since = now
        self.React = REACT_MIN + random:NextNumber() * (REACT_MAX - REACT_MIN)
    end
    if now - self.Since < self.React or now - self.Last < self.Wait then
        return
    end
    local action = Court.Action
    if (action ~= "" and action ~= nil) or not Court.free(mine) or Court.HandsOff then
        return
    end
    local remote = Court.input("Dribble")
    if not remote then
        return
    end
    local direction: Vector3 = Court.heading() or Court.flat(root.CFrame.LookVector)
    if direction.Magnitude < 0.01 then
        return
    end
    direction = direction.Unit
    local hand = if mine:GetAttribute("Hand") == "L" then "L" else "R"
    local picks: { string } = self.Picks
    table.clear(picks)
    for _, entry in Config.MOVE_KEYS do
        local move = entry[2]
        if read("AutoMove" .. move) == true and not (read("StayInbounds") == true and Court.backsOut(root, move, hand)) then
            table.insert(picks, move)
        end
    end
    if #picks == 0 then
        return
    end
    if #picks > 1 then
        local at = table.find(picks, self.Move)
        if at then
            table.remove(picks, at)
        end
    end
    local move = picks[random:NextInteger(1, #picks)]
    local chosen = Config.MOVE_INPUTS[move][hand]
    self.Move = move
    self.Last = now
    self.Wait = COOLDOWN_MIN + random:NextNumber() * (COOLDOWN_MAX - COOLDOWN_MIN)
    local hook = Env.get("__PBShootHook")
    local copied = if type(hook) == "table" and type(hook.Dribbles) == "table" then hook.Dribbles else nil
    local template: any = nil
    if copied then
        local keys: { string } = self.Keys
        table.clear(keys)
        for key, args in copied do
            if type(key) == "string" and type(args) == "table" and type(args[1]) == "string" then
                table.insert(keys, key)
            end
        end
        if #keys > 0 then
            table.sort(keys)
            template = copied[keys[1]]
        end
    end
    if template then
        local args = template
        local count = args.n or #args
        local sent: { any } = table.create(count)
        for index = 1, count do
            local value = args[index]
            local kind = typeof(value)
            if kind == "Vector3" and value.Magnitude > 0.01 and value.Magnitude < 1.5 then
                value = direction * value.Magnitude
            end
            sent[index] = value
        end
        sent[1] = chosen
        Court.send(remote, table.unpack(sent, 1, count))
        return
    end
    local context: Map = self.Context
    context.Mine = mine
    context.Key = chosen
    context.Sprint = Court.sprintHeld() or mine:GetAttribute("Sprinting") == true
    context.Heading = Court.heading() or Vector3.zero
    context.Before = mine:GetAttribute("LastDribblePackage")
    Court.fire("Dribble", FORMS, moved, nil, context)
end

return AutoDribble
end
modules["autodunk"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Config: typeof(require("./config")) = import("config")
local Drive: typeof(require("./drive")) = import("drive")

local AutoDunk = {}
AutoDunk.__index = AutoDunk

local COOLDOWN = 2
local WINDOW_MIN = 4.6
local WINDOW_MAX = 11
local DRIVE_START = 20
local DRIVE_SWITCH = 14
local DRIVE_MIN = 6
local DRIVE_MAX = 13
local DRIVE_PACE = 15.5
local STAND_AT = 8
local RUN_SPEED = 16.8
local FACING = 0.35
local FRONT_CONE = 0.34
local FRONT_AIM = 0.6

local RELEASE_SPACE = { Shoot = false, Input = "E", UseSpace = true }
local PRESS_SPACE = { Shoot = true, Input = "E", UseSpace = true }

local flat = Court.flat

function AutoDunk.new(read: (string) -> any, autoGreen: any, player: any): any
    return setmetatable({
        Read = read,
        AutoGreen = autoGreen,
        Player = player,
        Last = -math.huge,
        Run = false,
        Holding = false,
        Owned = false,
        FiredAt = 0,
        SeenAt = nil :: number?,
        HoldGoal = nil :: Vector3?,
        Defense = nil :: any,
    }, AutoDunk)
end

function AutoDunk.idle(self: any)
    self.Run = false
    Court.hold("Dunk", false)
    Drive.clear("Dunk")
end

function AutoDunk.finish(self: any, now: number, on: boolean)
    local lost = not Court.HasBall and Court.Action ~= "Dunking" and now - self.FiredAt >= 0.2
    if not self.SeenAt and (Court.Action == "Dunking" or now - self.FiredAt >= 1.2 or not on or lost) then
        self.SeenAt = now
    end
    local seen: number? = self.SeenAt
    if seen and now - seen >= 0.15 then
        if not self.Owned then
            local remote = Court.input("Shoot")
            if remote then
                Court.send(remote, RELEASE_SPACE)
            end
        end
        self.Holding = false
        self.Owned = false
        self.HoldGoal = nil
        self.SeenAt = nil
    end
end

function AutoDunk.step(self: any, now: number)
    local read = self.Read
    local on = read("AutoDunk") == true
    if self.Holding then
        self:finish(now, on)
    end
    if not on then
        self.Run = false
    end
    local move = on and read("DunkMove") == true and not Court.Stopped
    local goal: Vector3? = if self.Holding then self.HoldGoal else nil
    local run = false
    if self.Holding and (Court.Action == "Dunking" or Court.Action == "Shooting") then
        goal = nil
    end
    if on and now - self.Last >= COOLDOWN and not self.Holding then
        goal, run = self:plan(now, move)
    elseif self.Holding and goal then
        run = true
    end
    if move and goal then
        Drive.set("Dunk", goal, RUN_SPEED, false, true)
        Court.hold("Dunk", run)
    else
        Court.hold("Dunk", false)
        Drive.clear("Dunk")
    end
end

function AutoDunk.plan(self: any, now: number, move: boolean): (Vector3?, boolean)
    local read = self.Read
    local mine, root = Court.Mine, Court.Root
    if not mine or not root or not Court.HasBall then
        self.Run = false
        return nil, false
    end
    local action = Court.Action
    if (action ~= "" and action ~= "Dribbling" and action ~= "Pushing" and action ~= nil) or Court.stunned(mine) or Court.Forced or Court.HandsOff then
        return nil, false
    end
    local auto = move and not Court.steering(mine)
    local rim, distance = Court.facingRim(root, FACING, read("DunkRange") or 30)
    local defense = self.Defense
    local attack = if defense then defense:attackRim() else nil
    if attack and rim ~= attack then
        rim = nil
    end
    if not rim and auto then
        local near: number?, closest: any? = nil, attack
        if closest then
            near = flat(closest.Position - root.Position).Magnitude
        else
            near, closest = Court.rimDistance(root.Position)
        end
        if near and closest and near <= (read("DunkRange") or 30) then
            rim, distance = closest, near
        end
    end
    if not rim then
        self.Run = false
        return nil, false
    end
    if read("DunkOpenOnly") == true and Court.nearestFoe(root.Position) <= (read("OpenRange") or 6) * (1 - self.AutoGreen:ignore()) then
        return nil, false
    end
    local here: Vector3 = root.Position
    local rimAt = Vector3.new(rim.Position.X, here.Y, rim.Position.Z)
    local out = flat(here - rimAt)
    local side = if distance > 0.1 then out / distance else -flat(root.CFrame.LookVector)
    local front = Court.front(rim)
    local cone = if front then side:Dot(front) else 1
    local aim = side
    if front and cone < FRONT_AIM then
        local across = side - front * cone
        local bent = if across.Magnitude > 0.05 then front * FRONT_AIM + across.Unit * math.sqrt(1 - FRONT_AIM * FRONT_AIM) else front
        aim = bent.Unit
    end
    local inFront = cone >= FRONT_CONE
    local part = Court.proxy()
    local velocity = if part then part.AssemblyLinearVelocity else Vector3.zero
    local planar = flat(velocity)
    local pace = planar.Magnitude
    local mode = read("DunkType") or Config.DUNK_BOTH
    local driving = mode == Config.DUNK_DRIVING or (mode == Config.DUNK_BOTH and (distance >= DRIVE_SWITCH or self.Run == true or pace >= DRIVE_PACE - 3))
    local goal: Vector3? = nil
    if not driving then
        self.Run = false
        if distance < WINDOW_MIN or distance > WINDOW_MAX or not inFront then
            return if auto then rimAt + aim * STAND_AT else nil, false
        end
        if pace >= 2 then
            return nil, false
        end
        self.Player.WantSprint = now + 0.4
    else
        if auto or self.Run or pace >= 2 then
            self.Player.WantSprint = now + 0.4
        end
        if not self.Run and auto then
            if distance < DRIVE_START or not inFront then
                return rimAt + aim * (DRIVE_START + 4), false
            end
            self.Run = true
        end
        goal = if auto then rimAt + aim * 2.5 else nil
        local toward = if distance > 0.1 then -planar:Dot(side) else 0
        if distance > DRIVE_MAX or distance < DRIVE_MIN or pace < DRIVE_PACE or toward < DRIVE_PACE * 0.8 or not inFront then
            if distance < DRIVE_MIN or (self.Run and not inFront) then
                self.Run = false
            end
            return goal, self.Run == true
        end
    end
    if mine:GetAttribute("Sprinting") ~= true or action == "Dribbling" or mine:GetAttribute("CanMove") == false then
        return goal, self.Run == true
    end
    self.Last = now
    self.Holding = true
    self.FiredAt = now
    self.SeenAt = nil
    self.HoldGoal = goal
    self.Run = false
    self.Owned = self.AutoGreen:begin(true)
    if not self.Owned then
        local shoot = Court.input("Shoot")
        if shoot then
            Court.send(shoot, PRESS_SPACE)
        end
    end
    local jump = Court.input("Jump")
    if jump then
        Court.send(jump)
    end
    return goal, goal ~= nil
end

function AutoDunk.claims(self: any, distance: number): boolean
    if self.Holding or self.Run then
        return true
    end
    local read = self.Read
    if distance > (read("DunkRange") or 30) then
        return false
    end
    local root = Court.Root
    if read("DunkMove") == true then
        if read("DunkOpenOnly") == true and root and Court.nearestFoe(root.Position) <= (read("OpenRange") or 6) * (1 - self.AutoGreen:ignore()) then
            return false
        end
        return true
    end
    local rim = if root then Court.facingRim(root, FACING, read("DunkRange") or 30) else nil
    if not rim then
        return false
    end
    local ahead, aside = Court.frontOf(rim, root.Position)
    if ahead and ahead < FRONT_CONE * math.sqrt(ahead * ahead + aside * aside) then
        return false
    end
    local mode = read("DunkType") or Config.DUNK_BOTH
    local part = Court.proxy()
    local velocity = if part then flat(part.AssemblyLinearVelocity) else Vector3.zero
    local pace = velocity.Magnitude
    local toRim = flat(rim.Position - root.Position)
    if mode ~= Config.DUNK_STANDING and toRim.Magnitude > 0.1 and velocity:Dot(toRim.Unit) >= 8 then
        return true
    end
    if mode ~= Config.DUNK_DRIVING and distance >= WINDOW_MIN and distance <= WINDOW_MAX and pace < 2 then
        return true
    end
    return mode ~= Config.DUNK_STANDING and distance >= DRIVE_MIN and distance <= DRIVE_START and pace >= DRIVE_PACE - 3
end

function AutoDunk.shutdown(self: any)
    if self.Holding and not self.Owned then
        local remote = Court.input("Shoot")
        if remote then
            Court.send(remote, RELEASE_SPACE)
        end
    end
    self.Holding = false
    self.Owned = false
    self.HoldGoal = nil
    self:idle()
end

return AutoDunk
end
modules["autogreen"] = function(...)

local import: (string) -> any = ...
local Config: typeof(require("./config")) = import("config")
local Court: typeof(require("./court")) = import("court")
local Env: typeof(require("./env")) = import("env")
local Hook: typeof(require("./hook")) = import("hook")
local Tune: typeof(require("./greentune")) = import("greentune")

local AutoGreen = {}
AutoGreen.__index = AutoGreen

type Map = { [string]: any }

local LEARNED = "__PBPeaks"
local PEAK_FILE = "oklo scripts/practicalbasketball/peaks.json"
local TIMING_PERFECT = 5

local TAP_TIMEOUT = 0.8
local HOLD_TIMEOUT = 4.5
local DUNK_TIMEOUT = 0.9
local FAKE_WINDOW = 0.27
local LAYUP_RANGE = 13
local LOST_GRACE = 0.3
local SERVER_STEP = 1 / 60
local STALL = 0.075

local METERED: { [string]: boolean } = { Shooting = true, Dunking = true, ContactLayup = true, ClutchLayup = true }
local PRESHOT: { [string]: boolean } = { Gathering = true, CatchingPass = true, PassTransition = true, CatchingLob = true, AwaitingPass = true }
local WAITING: { [string]: boolean } = { Dribbling = true, Gathering = true, CatchingPass = true, PassTransition = true, CatchingLob = true, AwaitingPass = true }

local PRESS = { Shoot = true, Input = "E" }
local PRESS_SPACE = { Shoot = true, Input = "E", UseSpace = true }
local RELEASE = { Shoot = false }

AutoGreen.METERED = METERED
AutoGreen.PRESHOT = PRESHOT

local function learned(): Map
    local store = Env.get(LEARNED)
    if type(store) ~= "table" then
        store = Env.readJson(PEAK_FILE) or {}
        Env.set(LEARNED, store)
    end
    return store
end

local function shotSpeed(character: any): number
    local value = character:GetAttribute("ShotSpeed")
    return if type(value) == "number" and value > 0.05 then value else 1
end

local function meterKind(character: any, meters: { any }): string?
    for index = #meters, 1, -1 do
        local gui = meters[index]
        if not gui:IsDescendantOf(character) then
            table.remove(meters, index)
        elseif gui.Enabled and string.sub(gui.Name, -5) == "Meter" then
            return string.sub(gui.Name, 1, -6)
        end
    end
    return nil
end

local function hiddenKind(meters: { any }): string?
    local found: string? = nil
    for _, gui in meters do
        local name = gui.Name
        if string.sub(name, -5) == "Meter" then
            local kind = string.sub(name, 1, -6)
            local value = Config.PEAKS[kind] or learned()[kind]
            if type(value) == "number" then
                if found and found ~= kind then
                    return nil
                end
                found = kind
            end
        end
    end
    return found
end

local function liveShot(character: any, action: any, meters: { any }): boolean
    if METERED[action] then
        return true
    end
    if character:GetAttribute("ReleasedShot") ~= false or WAITING[action] then
        return false
    end
    return meterKind(character, meters) ~= nil
end

AutoGreen.liveShot = liveShot

function AutoGreen.new(read: (string) -> any, notify: (string) -> ()): any
    return setmetatable({
        Read = read,
        Notify = notify,
        Links = {} :: { any },
        Meters = {} :: { any },
        Character = nil :: any,
        Shot = nil :: any,
        LastAuto = -math.huge,
        LastPress = -math.huge,
        IdleAt = 0,
        LostAt = nil :: any,
        Warned = {} :: Map,
        Press = nil :: any,
        Held = nil :: any,
        Own = false,
        Armed = false,
        HasBall = false,
        HoldOk = false,
        KeyDown = nil :: any,
        LastKind = nil :: any,
        Hooked = false,
        HookBound = false,
        HookMode = nil :: any,
        TriedHook = false,
        Binding = false,
        HookCheck = 0,
        HookFailed = nil :: any,
        Stopped = false,
        Feedback = nil :: any,
        Stats = { Total = 0, Perfect = 0, Streak = 0, Last = "-" },
        Rates = {} :: { [string]: number },
        Tuner = Tune.new(),
        Migrated = false,
        StatsText = nil :: any,
        ServerDown = false,
        TeamBallAt = -math.huge,
        TapConvert = nil :: any,
        TapOn = false,
        PressSent = nil :: any,
        ShotSeenAt = nil :: any,
        PlantUntil = nil :: any,
        PlantRestore = nil :: any,
    }, AutoGreen)
end

function AutoGreen.ignore(self: any): number
    local value = tonumber(self.Read("IgnoreContest")) or 0
    return math.clamp(value / 100, 0, 1)
end

function AutoGreen.seesCalls(self: any): boolean
    return self.HookBound == true
end

local PING_FLOOR = 0.027
local OLD_FLOOR = 0.012
local PING_KEY = "%lead"
local VERSION_KEY = "@v"
local STORE_VERSION = 2
local BIAS_LIMIT = 0.25

local function currentPing(): number
    local ping = Court.PingSteady
    if type(ping) ~= "number" or ping ~= ping then
        return Court.Ping
    end
    return ping
end

function AutoGreen.pingLead(self: any): number
    local ping = currentPing()
    local read = self.Read
    if read("AutoPing") == false then
        return ping * (read("PingComp") or 100) / 100
    end
    return math.max(0, ping - PING_FLOOR)
end

function AutoGreen.migrate(self: any)
    self.Migrated = true
    local store = learned()
    if store[VERSION_KEY] == STORE_VERSION then
        return
    end
    local shift = OLD_FLOOR - PING_FLOOR
    local scale = store[PING_KEY]
    store[PING_KEY] = nil
    if type(scale) == "number" and scale == scale then
        shift += (1 - math.clamp(scale, 0.5, 1.4)) * currentPing()
    end
    local keys: { string } = {}
    for key, value in store do
        if type(key) == "string" and string.sub(key, 1, 1) == "~" and type(value) == "number" then
            table.insert(keys, key)
        end
    end
    for _, key in keys do
        store[key] = math.clamp(store[key] + shift, -BIAS_LIMIT, BIAS_LIMIT)
    end
    store[VERSION_KEY] = STORE_VERSION
    Env.writeJson(PEAK_FILE, store)
end

function AutoGreen.expectsPass(self: any): boolean
    local now = os.clock()
    if Court.FoeBall or Court.FoeHeld or now - (self.FoeBallAt or -math.huge) < 1.5 then
        return false
    end
    if Court.TeamBall or now - (self.TeamBallAt or -math.huge) < 1.2 or Court.Dead then
        return true
    end
    local root = Court.Root
    return root ~= nil and Court.ballNear(root.Position, 12) == true
end

function AutoGreen.plant(self: any, mine: any)
    if self.Read("PlantedShot") ~= true or self.DunkPress == true then
        return
    end
    local root = Court.root(mine)
    local rimAt = if root then Court.rimDistance(root.Position) else nil
    if rimAt ~= nil and rimAt <= LAYUP_RANGE then
        return
    end
    local now = os.clock()
    self.PlantUntil = now + 1.4
    self.PlantRestore = now + 3
    local remote = Court.input("MoveDirection")
    if remote then
        Court.send(remote, Vector3.zero)
    end
end

function AutoGreen.physics(self: any)
    local limit: number? = self.PlantUntil
    if not limit then
        return
    end
    local now = os.clock()
    local action = Court.Action
    local shotOn = self.Press ~= nil or (self.Shot ~= nil and not self.Shot.Fired)
    if now < limit and shotOn and not METERED[action] then
        local _, mover = Court.proxy()
        if mover then
            mover.Velocity = Vector3.zero
        end
        return
    end
    if shotOn and now < limit then
        return
    end
    local remote = Court.input("MoveDirection")
    local sent = remote ~= nil and Court.send(remote, Court.heading() or Vector3.zero)
    if sent or now > (self.PlantRestore or now) then
        self.PlantUntil = nil
        self.PlantRestore = nil
    end
end

function AutoGreen.onDribble(self: any)
    if self.Press == nil or self.KeyDown == true then
        return
    end
    local shot: any = self.Shot
    if shot and shot.Fired then
        return
    end
    local character = self.Character
    if character and liveShot(character, character:GetAttribute("Action"), self.Meters) then
        return
    end
    self:settle()
end

function AutoGreen.allowed(self: any): boolean
    return true
end

function AutoGreen.peak(self: any, kind: string): number?
    local value = Config.PEAKS[kind] or learned()[kind]
    return if type(value) == "number" then value else nil
end

function AutoGreen.canHold(self: any): boolean
    return self:allowed()
end

function AutoGreen.fire(self: any, args: Map): boolean
    local remote = Court.input("Shoot")
    if not remote then
        if not self.Warned.Remote then
            self.Warned.Remote = true
            self.Notify("The shoot remote was not found, Auto Green cannot release")
        end
        return false
    end
    return Court.send(remote, args)
end

function AutoGreen.send(self: any)
    self.Planned = self.NextPlan
    self.NextPlan = nil
    self.Swallow = self.KeyDown == true
    self.Press = nil
    self.Held = nil
    self.Own = false
    self.LostAt = nil
    local shot: any = self.Shot
    if shot then
        shot.Fired = true
    end
    local owed = self.ServerDown == true or not self:seesCalls()
    self.ServerDown = false
    if not owed then
        return
    end
    if self:fire(RELEASE) then
        self.LastAuto = os.clock()
    end
end

function AutoGreen.settle(self: any)
    if self.Held ~= nil then
        self:send()
    else
        self.Press = nil
        self.Own = false
        self.LostAt = nil
    end
end

function AutoGreen.release(self: any)
    local shot: any = self.Shot
    if not shot or shot.Fired then
        return
    end
    shot.Fired = true
    local character = self.Character
    if not character or not liveShot(character, character:GetAttribute("Action"), self.Meters) then
        self:settle()
        return
    end
    local steady = (shot.Gap or 0) < math.max(STALL, 0.04 + Court.Ping * 0.6) and (shot.LongFrame or 0) < STALL
    local key = if shot.Kind then self:variant(shot, shot.Kind) else nil
    self.NextPlan = {
        Kind = key,
        Clean = shot.ReleaseAt ~= nil and shot.Timed == true and shot.Sloppy == nil and steady,
        Lead = 0 - self:bias(key or ""),
        Ping = currentPing(),
    }
    self:send()
end

function AutoGreen.onPress(self: any)
    local read = self.Read
    if self.Stopped or read("AutoGreen") ~= true then
        return
    end
    local mine = Court.mine()
    if not mine or (not Court.holds(mine) and not PRESHOT[mine:GetAttribute("Action")]) then
        if mine and (self.KeyDown == true or self.Held ~= nil) and self:expectsPass() then
            self.EarlyAt = os.clock()
        end
        return
    end
    self.EarlyAt = nil
    local shot: any = self.Shot
    if shot and shot.Fired then
        return
    end
    if self.Press ~= nil then
        return
    end
    local now = os.clock()
    self.Press = now
    self.LastPress = now
    self.IdleAt = now
    self.LostAt = nil
    local nearRim = false
    if read("LayupGreen") == false then
        local root = Court.root(mine)
        local rimAt = if root then Court.rimDistance(root.Position) else nil
        nearRim = rimAt ~= nil and rimAt <= LAYUP_RANGE
    end
    self.HoldOk = not nearRim and (self.DunkPress == true or self:canHold())
    self:plant(mine)
end

function AutoGreen.begin(self: any, useSpace: boolean?, force: boolean?): boolean
    if self.Stopped or self.Read("AutoGreen") ~= true or self.Press ~= nil then
        return false
    end
    if not useSpace and not force and not self:canHold() then
        return false
    end
    self.DunkPress = useSpace == true
    self:onPress()
    local press = self.Press
    if press == nil then
        return false
    end
    if not self:fire(if useSpace then PRESS_SPACE else PRESS) then
        self.Press = nil
        return false
    end
    self.ServerDown = true
    self.Held = press
    self.DunkPress = useSpace == true
    self.Own = true
    self.HoldOk = true
    return true
end

function AutoGreen.earlyWindow(self: any): number
    return math.max(0.3, math.min(Court.Ping, 0.6) + 0.15)
end

function AutoGreen.holding(self: any): boolean
    if self.Armed ~= true then
        return false
    end
    local early = self.EarlyAt
    if early ~= nil and self.Press == nil and os.clock() - early < self:earlyWindow() then
        return true
    end
    if self.PressPending == true and self.Press == nil then
        return self.HoldMode ~= true
    end
    return self.Press ~= nil and self.HoldOk == true
end

function AutoGreen.pressed(self: any)
    if self.Press == nil and self.Held == nil and self.PressPending ~= true then
        self.PressSent = os.clock()
    end
end

function AutoGreen.fakes(self: any): boolean
    if self.TapOn == true or self.Own == true or self.DunkPress == true or self.Held ~= nil then
        return false
    end
    local sent: number? = self.PressSent
    if not sent or (self.Press == nil and self.PressPending ~= true) then
        return false
    end
    local start: number = sent
    local seen: number? = self.ShotSeenAt
    if seen and seen > sent then
        start = math.max(sent, seen - math.min(Court.Ping, 0.6))
    end
    return os.clock() - start < FAKE_WINDOW
end

function AutoGreen.fake(self: any)
    self.PressPending = false
    self.ServerDown = false
    self:passed()
end

function AutoGreen.shootCall(self: any, data: any): boolean
    if type(data) ~= "table" then
        return false
    end
    local flag = rawget(data, "Shoot")
    if flag == true then
        self:pressed()
        self.KeyDown = true
        self.Swallow = false
        self.ServerDown = true
        self.DunkPress = rawget(data, "UseSpace") == true
        self:onPress()
        return false
    end
    if flag ~= false then
        return false
    end
    self.KeyDown = false
    if rawget(data, "Input") ~= nil then
        if self.Read("TapShoot") == true and (self.TapConvert ~= nil or (self.Armed == true and self.Press ~= nil and self.HoldOk == true and self.ServerDown == true)) then
            return true
        end
        self.TapAt = os.clock()
        if self:convertsTap(data) then
            self.TapConvert = { Data = data, At = os.clock() }
            return true
        end
        self.ServerDown = false
        return false
    end
    if self.Swallow == true then
        self.Swallow = false
        return true
    end
    if self:fakes() then
        self:fake()
        return false
    end
    if self:holding() then
        if self.Held == nil then
            self.Held = os.clock()
        end
        return true
    end
    self.ServerDown = false
    self:passed()
    return false
end

function AutoGreen.convertsTap(self: any, data: any): boolean
    if self.Armed ~= true or self.HasBall ~= true or rawget(data, "Input") ~= "E" then
        return false
    end
    if self.Press ~= nil or self.Held ~= nil or self.Shot ~= nil or self.TapConvert ~= nil then
        return false
    end
    local action = Court.Action
    if action == "Dribbling" or action == "Dunking" or METERED[action] then
        return false
    end
    return self.Read("TapShoot") == true
end

function AutoGreen.passed(self: any)
    if self.Held == nil then
        self.Press = nil
        self.LostAt = nil
    end
end

function AutoGreen.sample(self: any, character: any)
    if character ~= self.Character then
        return
    end
    local offset: any = character:GetAttribute("meterOffset")
    local kindOf = typeof(offset)
    if kindOf ~= "Vector2" then
        return
    end
    local value: number = -math.abs(offset.X) - math.abs(offset.Y)
    local action = character:GetAttribute("Action")
    if not liveShot(character, action, self.Meters) then
        self.Shot = nil
        return
    end
    local now = os.clock()
    local read = self.Read
    local shot: any = self.Shot
    if not shot then
        local sloppy: number? = nil
        if math.random() > (read("PerfectChance") or 100) / 100 then
            sloppy = (if math.random() < 0.5 then -1 else 1) * (0.04 + math.random() * 0.05)
        end
        local nearRim = false
        if not self.Own and read("LayupGreen") == false then
            local root = Court.root(character)
            local rimAt = if root then Court.rimDistance(root.Position) else nil
            nearRim = rimAt ~= nil and rimAt <= LAYUP_RANGE
        end
        self.Shot = {
            T0 = now,
            V0 = value,
            Low = value,
            Scale = shotSpeed(character),
            Fired = false,
            Kind = nil,
            Sloppy = sloppy,
            Timed = not nearRim and (self.DunkPress == true or action == "Dunking" or self.HoldOk == true or self:allowed()),
            DunkAt = if action == "Dunking" then now + DUNK_TIMEOUT else nil,
        }
        return
    end
    if value < shot.Low then
        shot.Low = value
    end
    if not shot.Fired then
        shot.Gap = math.max(shot.Gap or 0, now - (shot.SeenAt or now))
        shot.SeenAt = now
    end
    if value - shot.Low > 0.012 then
        shot.Turned = true
    elseif not shot.Turned and now > shot.T0 then
        local at = now - shot.T0
        if not shot.Ln then
            shot.Ln, shot.Lt, shot.Lv, shot.Ltt, shot.Ltv = 1, 0, shot.V0, 0, 0
        end
        shot.Ln += 1
        shot.Lt += at
        shot.Lv += value
        shot.Ltt += at * at
        shot.Ltv += at * value
    end
    if shot.Fired then
        if shot.Kind and not shot.NewRate and not shot.Turned and (shot.Ln or 0) >= 8 then
            self:learnRate(shot)
        end
        return
    end
    if read("AutoGreen") ~= true or not shot.Timed then
        if self.Held ~= nil then
            self:release()
        end
        return
    end
    local elapsed = now - shot.T0
    if elapsed < 0.02 then
        if now == shot.T0 then
            shot.V0 = value
        end
        return
    end
    local kind: string = shot.Kind or meterKind(character, self.Meters) or ""
    if kind ~= "" and not shot.Kind then
        local store = learned()
        if store["@last"] ~= kind then
            store["@last"] = kind
            Env.writeJson(PEAK_FILE, store)
        end
    end
    if kind == "" then
        if elapsed < 0.12 then
            return
        end
        local last = learned()["@last"]
        kind = hiddenKind(self.Meters) or (if type(last) == "string" and self:peak(last) then last else nil) or (if action == "Dunking" then "Dunk" else "Shot")
    end
    if not shot.Kind then
        shot.Kind = kind
        self.LastKind = kind
    end
    local peak = self:peak(kind)
    if not peak then
        if value - shot.Low > 0.012 then
            local store = learned()
            store[kind] = shot.Low
            Env.writeJson(PEAK_FILE, store)
            self:release()
        end
        return
    end
    if value - shot.Low > 0.012 then
        self:release()
        return
    end
    shot.Peak = peak
    shot.Latest = value
    shot.Fresh = true
end

function AutoGreen.plan(self: any, now: number)
    local shot: any = self.Shot
    shot.Fresh = false
    local value: number = shot.Latest
    local peak: number = shot.Peak
    local kind: string = shot.Kind
    local read = self.Read
    local elapsed = now - shot.T0
    if not shot.N then
        shot.N, shot.St, shot.Sv, shot.Stt, shot.Stv = 1, 0, shot.V0, 0, 0
    end
    shot.N += 1
    shot.St += elapsed
    shot.Sv += value
    shot.Stt += elapsed * elapsed
    shot.Stv += elapsed * value
    local speed = (value - shot.V0) / elapsed
    local level = value
    local spread = shot.N * shot.Stt - shot.St * shot.St
    local saved = learned()["#" .. kind]
    local scale: number = shot.Scale or 1
    local base: number? = self.Rates[kind] or (if type(saved) == "number" then saved else nil)
    local known: number? = if base then base * scale else nil
    if shot.N >= 6 and spread > 1e-9 then
        speed = (shot.N * shot.Stv - shot.St * shot.Sv) / spread
        level = (shot.Sv - speed * shot.St) / shot.N + speed * elapsed
        if shot.N >= 8 then
            local measured = speed / scale
            self.Rates[kind] = if base then base + (measured - base) * 0.5 else measured
            shot.NewRate = self.Rates[kind]
        end
    elseif known then
        speed = known
        level = (shot.Sv - speed * shot.St) / shot.N + speed * elapsed
    elseif shot.N >= 4 and spread > 1e-9 then
        speed = (shot.N * shot.Stv - shot.St * shot.Sv) / spread
        level = (shot.Sv - speed * shot.St) / shot.N + speed * elapsed
    end
    if speed >= -0.05 or shot.Frozen then
        return
    end
    local remaining = (peak - level) / speed
    local delay = remaining - math.min(self.FrameDt or 0, 1 / 60) * 0.5 - SERVER_STEP * 0.5 - self:pingLead() + (read("GreenOffset") or 0) / 1000 + (shot.Sloppy or 0) + self:bias(self:variant(shot, kind))
    shot.Value = value
    shot.SampleAt = now
    shot.Speed = speed
    shot.Peak = peak
    local trusted = shot.N >= 6 or known ~= nil
    if not trusted and shot.N < 3 then
        return
    end
    shot.ReleaseAt = now + delay
    if delay <= 0 then
        self:release()
    elseif delay < 0.03 and trusted then
        shot.Frozen = true
    end
end

function AutoGreen.learnRate(self: any, shot: any)
    local n = shot.Ln
    local spread = n * shot.Ltt - shot.Lt * shot.Lt
    if spread <= 1e-9 then
        return
    end
    local speed = (n * shot.Ltv - shot.Lt * shot.Lv) / spread
    if speed >= -0.05 then
        return
    end
    local kind: string = shot.Kind
    local measured = speed / (shot.Scale or 1)
    local saved = learned()["#" .. kind]
    local base: number? = self.Rates[kind] or (if type(saved) == "number" then saved else nil)
    self.Rates[kind] = if base then base + (measured - base) * 0.2 else measured
    shot.NewRate = self.Rates[kind]
    local store = learned()
    store["#" .. kind] = shot.NewRate
    Env.writeJson(PEAK_FILE, store)
end

function AutoGreen.variant(self: any, shot: any, kind: string): string
    if shot.Variant == nil and self.VariantAt and math.abs(self.VariantAt - shot.T0) < 1 then
        shot.Variant = self.Variant
    end
    local size = shot.Variant
    if type(size) ~= "number" or size ~= size or size <= 0 then
        return kind
    end
    return kind .. "@" .. tostring(math.floor(size * 20 + 0.5))
end

function AutoGreen.bias(self: any, key: string): number
    if self.Read("AutoCalibrate") == false then
        return 0
    end
    if not self.Migrated then
        self:migrate()
    end
    local store = learned()
    local value = store["~" .. key]
    if type(value) ~= "number" then
        local base = string.match(key, "^(.-)@")
        value = if base then store["~" .. base] else nil
    end
    return if type(value) == "number" then value else 0
end

function AutoGreen.calibrate(self: any, kind: string?, timing: number, applied: number?, ping: number?)
    if not kind or kind == "" or self.Read("AutoCalibrate") == false then
        return
    end
    if type(timing) ~= "number" or timing < 1 or timing > 8 or timing % 1 ~= 0 then
        return
    end
    local store = learned()
    local key = "~" .. kind
    local stored = self:bias(kind)
    local before = if type(applied) == "number" then applied else 0 - stored
    local lead = self.Tuner:observe(kind, timing, before, ping, 0 - stored)
    store[key] = math.clamp(0 - lead, -BIAS_LIMIT, BIAS_LIMIT)
    Env.writeJson(PEAK_FILE, store)
end

function AutoGreen.resetCalibration(self: any)
    self.Tuner:reset()
    local store = learned()
    local keys: { string } = {}
    for key, value in store do
        if type(key) == "string" and key ~= VERSION_KEY and (string.sub(key, 1, 1) == "~" or type(value) == "number") then
            table.insert(keys, key)
        end
    end
    for _, key in keys do
        store[key] = nil
    end
    local saved = Env.writeJson(PEAK_FILE, store)
    pcall(self.Notify, if saved then "Calibration reset" else "Calibration reset, could not save the file")
end

function AutoGreen.rated(self: any, timing: number)
    local shot: any = self.Shot
    local mine = os.clock() - self.LastAuto < 2
    local plan: any = self.Planned
    self.Planned = nil
    if mine and plan and plan.Clean and plan.Kind then
        self:calibrate(plan.Kind, timing, plan.Lead, plan.Ping)
    end
    if shot and shot.Kind and timing == TIMING_PERFECT and not self:peak(shot.Kind) then
        local store = learned()
        store[shot.Kind] = shot.Low
        Env.writeJson(PEAK_FILE, store)
    end
    local record = self.Stats
    self.StatsText = nil
    record.Total += 1
    record.Last = Config.TIMINGS[timing] or "?"
    if self.Read("NotifyRelease") == true and mine then
        self.Notify(record.Last)
    end
    if timing == TIMING_PERFECT then
        record.Perfect += 1
        record.Streak += 1
    else
        record.Streak = 0
    end
end

function AutoGreen.detach(self: any)
    for _, link in self.Links do
        pcall(link.Disconnect, link)
    end
    table.clear(self.Links)
    table.clear(self.Meters)
    if self.Press ~= nil or self.Held ~= nil then
        self:settle()
    end
    self.Character = nil
    self.Shot = nil
end

function AutoGreen.attach(self: any, character: any)
    self:detach()
    if not character or self.Stopped then
        return
    end
    self.Character = character
    local links: { any } = self.Links
    local meters: { any } = self.Meters
    local function consider(descendant: any)
        if descendant:IsA("BillboardGui") and not table.find(meters, descendant) then
            table.insert(meters, descendant)
        end
    end
    table.insert(links, character:GetAttributeChangedSignal("meterOffset"):Connect(function()
        self:sample(character)
    end))
    table.insert(links, character:GetAttributeChangedSignal("Action"):Connect(function()
        if self.Character == character and character:GetAttribute("Action") == "Shooting" then
            self.ShotSeenAt = os.clock()
        end
        if self.Character == character and self.Shot and not liveShot(character, character:GetAttribute("Action"), meters) then
            self.Shot = nil
        end
    end))
    table.insert(links, character:GetAttributeChangedSignal("ReleasedShot"):Connect(function()
        local shot: any = self.Shot
        if shot and self.Character == character and character:GetAttribute("ReleasedShot") == true then
            shot.ReleasedAt = os.clock()
        end
    end))
    table.insert(links, character.DescendantAdded:Connect(consider))
    for _, descendant in character:GetDescendants() do
        consider(descendant)
    end
end

function AutoGreen.step(self: any, now: number, dt: number)
    local on = self.Read("AutoGreen") == true
    local action0 = Court.Action
    local character = Court.Mine
    if character ~= self.Character then
        self:attach(character)
    end
    self.Armed = on and character ~= nil
    self.TapOn = self.Read("TapShoot") == true
    self.HasBall = on and Court.HasBall
    self.HoldMode = true
    if self.Hooked then
        Hook.drain()
    end
    self.FrameDt = math.min(dt, 0.1)
    local watch: any = self.WatchHook
    if watch then
        watch.Sum += dt
        watch.Count += 1
        if now >= watch.Until then
            self.WatchHook = nil
            local average = watch.Sum / math.max(watch.Count, 1)
            if average > math.max(watch.Base * 1.8, 1 / 30) and self.HookMode == "hook" then
                pcall(Hook.remove)
                self.HookBound = false
                self.HookMode = nil
                self.HookFailed = "slow"
                self.Warned.Hook = true
                self.Notify("Auto Green turned its hook off, it slowed this executor down. Hold the shoot key until the green")
            end
        end
    else
        self.FrameAvg = (self.FrameAvg or dt) + (math.min(dt, 0.25) - (self.FrameAvg or dt)) * 0.05
    end
    if self.PressPending then
        self.PressPending = false
        self:onPress()
        if self.Held ~= nil and self.Press ~= nil and self.HoldOk ~= true then
            self:send()
        end
    end
    if Court.TeamBall and not Court.HasBall then
        self.TeamBallAt = now
    end
    if Court.FoeBall then
        self.FoeBallAt = now
    end
    local convert: any = self.TapConvert
    if convert then
        self.TapConvert = nil
        local started = false
        if on and Court.HasBall and self.Press == nil and self.Held == nil and self.Shot == nil and self.KeyDown ~= true then
            started = self:begin(false, true)
        end
        if not started then
            local remote = Court.input("Shoot")
            if remote then
                Court.send(remote, convert.Data)
            end
            self.ServerDown = false
        end
    end
    local early: number? = self.EarlyAt
    if early then
        if now - early > self:earlyWindow() or (self.KeyDown ~= true and self.Held == nil) or not on then
            self.EarlyAt = nil
        elseif Court.HasBall then
            self.EarlyAt = nil
            self:onPress()
        end
    end
    if self.Hooked and not self.HookFailed and now >= self.HookCheck then
        self.HookCheck = now + 2
        if self.HookBound and not Hook.owned(self) then
            self.HookBound = false
            self.Hooked = false
        end
    end
    if on and self.HookFailed and not self.Binding and now >= (self.WrapRetry or 0) and (self.Retries or 0) < 8 then
        self.Retries = (self.Retries or 0) + 1
        self.WrapRetry = now + 5 * self.Retries
        task.spawn(function()
            if self.Stopped or self.HookBound or self.Binding then
                return
            end
            self.Binding = true
            local ok, mode = Hook.bind(self, false, true)
            self.Binding = false
            if self.Stopped then
                pcall(Hook.remove)
            elseif ok then
                self.HookBound = true
                self.HookMode = mode
                self.HookFailed = nil
            end
        end)
    end
    if on and self.HookFailed and self.HookFailed ~= "slow" and (self.Retries or 0) >= 8 and not self.Binding and not self.Warned.Wrap then
        self.Warned.Wrap = true
        self.Notify("Auto Green could not hook the game input on this executor. Hold the shoot key until the green")
    end
    local action = action0
    local live = character ~= nil and liveShot(character, action, self.Meters)
    local shot: any = self.Shot
    if shot then
        if not live or (shot.ReleasedAt and now - shot.ReleasedAt >= 1.5) then
            self.Shot = nil
            shot = nil
        elseif not shot.Fired and on then
            shot.LongFrame = math.max(shot.LongFrame or 0, dt)
            if shot.Fresh then
                self:plan(now)
            end
            local at: number? = if shot.Fired then nil else shot.ReleaseAt
            if at then
                if now + math.min(dt, 0.05) * 0.5 >= at then
                    self:release()
                end
            elseif shot.Timed and shot.DunkAt and now >= shot.DunkAt then
                self:release()
            end
        end
    end
    local press: number? = self.Press
    if press then
        if not on or not character then
            self:settle()
        else
            local waiting = WAITING[action] == true and (action ~= "Dribbling" or now - press < 1.2)
            local busy = self.Shot ~= nil or live or waiting
            if busy then
                self.IdleAt = now
            end
            local lost = self.Held ~= nil and not busy and not Court.HasBall
            if not lost then
                self.LostAt = nil
            elseif not self.LostAt then
                self.LostAt = now
            end
            local limit = TAP_TIMEOUT
            if Court.HasBall and not busy then
                local root = Court.Root
                local rimAt = if root then Court.rimDistance(root.Position) else nil
                if rimAt ~= nil and rimAt <= 45 then
                    limit = 2
                end
            end
            if action == "Dunking" and self.Held ~= nil then
                self.DunkSince = self.DunkSince or now
                local planned: any = self.Shot
                local cap = if planned and planned.ReleaseAt and not planned.Fired then 1.8 else 0.9
                if now - self.DunkSince >= cap then
                    self.DunkSince = nil
                    self:send()
                    return
                end
            else
                self.DunkSince = nil
            end
            if now - self.IdleAt >= limit or now - press >= HOLD_TIMEOUT or (lost and now - self.LostAt >= LOST_GRACE) then
                self:settle()
            end
        end
    elseif self.Held ~= nil and self.EarlyAt == nil then
        self:send()
    end
end

function AutoGreen.greenWindow(self: any, now: number): boolean
    local shot: any = self.Shot
    if shot and not shot.Fired and shot.ReleaseAt and math.abs(shot.ReleaseAt - now) <= 0.08 then
        return true
    end
    return now - self.LastAuto < 0.35
end

function AutoGreen.hook(self: any, allowHook: boolean?)
    if self.Stopped or self.Binding or self.HookBound then
        return
    end
    if self.Hooked and (self.TriedHook or allowHook ~= true) then
        return
    end
    self.Binding = true
    local ok, mode = Hook.bind(self, allowHook == true)
    self.Binding = false
    if self.Stopped then
        pcall(Hook.remove)
        return
    end
    self.Hooked = true
    self.TriedHook = allowHook == true
    if ok then
        self.HookBound = true
        self.HookMode = mode
        self.HookFailed = nil
        if mode == "hook" then
            self.WatchHook = { Until = os.clock() + 3, Base = self.FrameAvg or (1 / 60), Sum = 0, Count = 0 }
        end
    else
        self.HookMode = nil
        self.HookFailed = mode or "unsupported"
    end
end

function AutoGreen.bind(self: any)
    task.spawn(function()
        local folder = Court.service("InterfaceService")
        local waited = 0
        while not folder and waited < 30 and not self.Stopped do
            waited += task.wait(1)
            folder = Court.service("InterfaceService")
        end
        if not folder or self.Stopped then
            return
        end
        local ok, remote = pcall(folder.WaitForChild, folder, "ShowFeedback", 30)
        if not ok or not remote or self.Stopped then
            return
        end
        self.Feedback = remote.OnClientEvent:Connect(function(character: any, _: any, timing: any)
            if character ~= nil and character == self.Character then
                local index = tonumber(timing)
                if index then
                    self:rated(index)
                end
            end
        end)
        local meters = Court.service("MeterService")
        local found, packet = pcall(function()
            return if meters then meters:WaitForChild("RegisterPacket", 30) else nil
        end)
        if not found or not packet or self.Stopped then
            return
        end
        if self.Registered then
            pcall(self.Registered.Disconnect, self.Registered)
        end
        self.Registered = packet.OnClientEvent:Connect(function(character: any, _: any, size: any)
            if character ~= nil and character == self.Character and type(size) == "number" then
                self.Variant = size
                self.VariantAt = os.clock()
            end
        end)
    end)
end

function AutoGreen.shutdown(self: any)
    self.Stopped = true
    self.Armed = false
    self.HasBall = false
    pcall(self.detach, self)
    self.Press = nil
    self.Held = nil
    local feedback = self.Feedback
    if feedback then
        self.Feedback = nil
        pcall(feedback.Disconnect, feedback)
    end
    local registered = self.Registered
    if registered then
        self.Registered = nil
        pcall(registered.Disconnect, registered)
    end
    if self.PlantUntil then
        local remote = Court.input("MoveDirection")
        if remote then
            Court.send(remote, Court.heading() or Vector3.zero)
        end
        self.PlantUntil = nil
        self.PlantRestore = nil
    end
    pcall(Hook.remove)
end

return AutoGreen
end
modules["autopass"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local AutoPass = {}
AutoPass.__index = AutoPass

type Map = { [string]: any }

local COOLDOWN = 1.5
local RETRY = 0.15
local OPEN = 8
local REACT_MIN = 0.2
local REACT_MAX = 0.4

local random = Random.new()

local function retarget(value: any, context: Map, depth: number): any
    local target, mine = context.Target, context.Mine
    local folder = mine.Parent
    if typeof(value) == "Instance" then
        if value:IsA("Player") then
            return Court.player(target) or target
        end
        if folder and value.Parent == folder and value ~= mine then
            return target
        end
        if folder and value:IsDescendantOf(folder) and not value:IsDescendantOf(mine) then
            return target:FindFirstChild(value.Name) or value
        end
        return value
    end
    if type(value) == "string" and folder and value ~= mine.Name and folder:FindFirstChild(value) then
        return target.Name
    end
    local kind = typeof(value)
    if kind == "Vector3" then
        local vector: any = value
        local theirs = Court.root(target)
        if theirs and vector.Magnitude > 2 then
            return theirs.Position
        end
        if theirs and vector.Magnitude > 0.01 then
            local aim = theirs.Position - context.Root.Position
            return if aim.Magnitude > 0.01 then aim.Unit * vector.Magnitude else vector
        end
        return vector
    end
    if type(value) == "table" and depth < 6 then
        local copy = {}
        for key, inner in value do
            copy[key] = retarget(inner, context, depth + 1)
        end
        return copy
    end
    return value
end

local function adapt(args: any, context: Map): any
    return retarget(args, context, 0)
end

local FORMS: { (any) -> ...any } = {
    function(context: any): ...any
        return { Player = context.Target.Name, PassType = 1 }
    end,
    function(context: any): ...any
        return context.Target
    end,
    function(context: any): ...any
        return context.Target.Name
    end,
}

local function passing(context: Map): boolean
    local mine = context.Mine
    return mine.Parent ~= nil and mine:GetAttribute("Action") == "Passing"
end

function AutoPass.new(read: (string) -> any): any
    return setmetatable({ Read = read, Last = -math.huge, Since = nil :: number?, React = REACT_MIN, Context = {} :: Map }, AutoPass)
end

local function pick(here: Vector3, openRange: number): any?
    local best: any? = nil
    local bestScore = -math.huge
    local chars, roots, foe = Court.Chars, Court.Roots, Court.Foe
    for index = 1, Court.Count do
        if not foe[index] then
            local theirs: Vector3 = roots[index].Position
            local distance = (theirs - here).Magnitude
            if distance >= 6 and distance <= 60 then
                local open = Court.nearestFoe(theirs)
                if open > openRange then
                    local rim = Court.rimDistance(theirs)
                    local score = math.min(open, 20) * 2 - distance * 0.4 - (rim or 0) * 0.3
                    if score > bestScore then
                        best = chars[index]
                        bestScore = score
                    end
                end
            end
        end
    end
    return best
end

function AutoPass.step(self: any, now: number)
    local read = self.Read
    if read("AutoPass") ~= true or now - self.Last < COOLDOWN then
        self.Since = nil
        return
    end
    local mine, root = Court.Mine, Court.Root
    if not mine or not root or not Court.HasBall then
        self.Since = nil
        return
    end
    local action = Court.Action
    if action == "Dribbling" then
        return
    end
    if (action ~= "" and action ~= nil) or not Court.free(mine) or Court.HandsOff then
        self.Since = nil
        return
    end
    local here: Vector3 = root.Position
    if Court.nearestFoe(here) > (read("PassPressure") or 6) then
        self.Since = nil
        return
    end
    local since = self.Since
    if not since then
        self.Since = now
        self.React = REACT_MIN + random:NextNumber() * (REACT_MAX - REACT_MIN)
        return
    end
    if now - since < self.React then
        return
    end
    self.Since = nil
    local target = pick(here, OPEN)
    if not target then
        self.Last = now - COOLDOWN + RETRY
        return
    end
    self.Last = now
    local context: Map = self.Context
    context.Target = target
    context.Mine = mine
    context.Root = root
    Court.fire("Pass", FORMS, passing, adapt, context)
end

return AutoPass
end
modules["autorebound"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local AutoRebound = {}
AutoRebound.__index = AutoRebound

local COOLDOWN = 1.2
local REACT_MIN = 0.08
local REACT_MAX = 0.2

local random = Random.new()

function AutoRebound.new(read: (string) -> any): any
    return setmetatable({ Read = read, Last = -math.huge, Since = nil :: number?, React = REACT_MIN }, AutoRebound)
end

local function ready(self: any): boolean
    local root = Court.Root
    local mine = Court.Mine
    if not root or not mine or Court.HasBall or Court.TeamBall or Court.FoeBall or Court.Dead or Court.HandsOff then
        return false
    end
    local action = Court.Action
    if (action ~= "" and action ~= nil) or not Court.free(mine) then
        return false
    end
    local ball = Court.ball()
    if not ball then
        return false
    end
    local where: Vector3 = ball.Position
    local velocity: Vector3 = Court.velocity(ball)
    local offset: Vector3 = where - root.Position
    local high = offset.Y
    if math.sqrt(offset.X * offset.X + offset.Z * offset.Z) > (self.Read("ReboundRange") or 8) or high < 2 or high > 12 or velocity.Y > 4 then
        return false
    end
    local _, rim = Court.rimDistance(where)
    if rim then
        local toRim = Vector3.new(rim.Position.X - where.X, 0, rim.Position.Z - where.Z)
        local away = toRim.Magnitude
        if away > 0.5 and away < 30 and where.Y > rim.Position.Y - 1.5 and (velocity.X * toRim.X + velocity.Z * toRim.Z) / away > 2 then
            return false
        end
    end
    return true
end

function AutoRebound.step(self: any, now: number)
    if self.Read("AutoRebound") ~= true or now - self.Last < COOLDOWN or not ready(self) then
        self.Since = nil
        return
    end
    local since = self.Since
    if not since then
        self.Since = now
        self.React = REACT_MIN + random:NextNumber() * (REACT_MAX - REACT_MIN)
        return
    end
    if now - since < self.React then
        return
    end
    local remote = Court.input("Jump")
    if not remote then
        return
    end
    self.Last = now
    self.Since = nil
    Court.send(remote)
end

return AutoRebound
end
modules["autoshoot"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local AutoShoot = {}
AutoShoot.__index = AutoShoot

local COOLDOWN = 1.6
local RETRY = 0.25
local LAYUP_RANGE = 13
local FRONT_CONE = 0.34
local RELEASE = 0.62
local JITTER = 0.15
local SETTLE = 0.2
local STILL = 0.15
local GONE = 0.3
local DEAD_MIN = 0.4
local DEAD_PING = 2.5
local DEAD_STEPS = 4

local random = Random.new()

function AutoShoot.new(read: (string) -> any, autoGreen: any): any
    return setmetatable({
        Read = read,
        AutoGreen = autoGreen,
        AutoDunk = nil :: any,
        Defense = nil :: any,
        Contest = nil :: any,
        Last = -math.huge,
        Hot = false,
        Since = nil :: number?,
        GroundAt = nil :: number?,
        Jitter = 0,
        Fired = false,
        Started = false,
        Left = false,
        PressAt = nil :: number?,
        IdleAt = nil :: number?,
        Stale = false,
        Misses = 0,
    }, AutoShoot)
end

local function target(root: any, range: number, attack: any?): (any?, number)
    local near, closest = Court.rimDistance(root.Position)
    if not near or not closest or (attack and closest ~= attack) then
        return nil, math.huge
    end
    if attack then
        return closest, near
    end
    local rim, distance = Court.facingRim(root, 0.2, range)
    if rim == closest then
        return rim, distance
    end
    if near <= LAYUP_RANGE then
        return closest, near
    end
    return nil, math.huge
end

local READY: { [string]: boolean } = { [""] = true, Dribbling = true, PickingUp = true, Rebounding = true, CatchingPass = true, PassTransition = true }
local SHOTS: { [string]: boolean } = { Shooting = true, Dunking = true, ContactLayup = true, ClutchLayup = true, Layup = true, MovingShot = true }
local SHAKEN: { [string]: boolean } = { [""] = true, Pushing = true }

local function carrying(mine: any): boolean
    local folder = mine:FindFirstChild("Attributes")
    local inner = if folder then folder:FindFirstChild("Basketball") else nil
    if inner and inner:IsA("ObjectValue") and inner.Value ~= nil then
        return true
    end
    local outer = mine:FindFirstChild("Basketball")
    if outer and outer:IsA("ObjectValue") and outer.Value ~= nil then
        return true
    end
    local carried = mine:GetAttribute("Basketball")
    return carried ~= nil and carried ~= false and carried ~= ""
end

function AutoShoot.clear(self: any)
    self.Fired = false
    self.Started = false
    self.Left = false
    self.GoneAt = nil
    self.PressAt = nil
    self.IdleAt = nil
    self.Stale = false
end

function AutoShoot.dead(self: any, now: number, mine: any): boolean
    local press = self.PressAt
    if not press or self.Started then
        return false
    end
    local action = Court.Action
    if (action ~= "" and action ~= nil) or Court.stunned(mine) then
        self.IdleAt = nil
        return false
    end
    self.IdleAt = self.IdleAt or now
    local window = math.max(DEAD_MIN, Court.Ping * DEAD_PING + 0.15)
    return now - press >= window and now - self.IdleAt >= window * 0.5
end

function AutoShoot.latch(self: any, now: number, mine: any?, real: boolean)
    if not self.Fired then
        return
    end
    local green = self.AutoGreen
    local metered = green.METERED
    local action = Court.Action
    if mine and ((metered and metered[action]) or SHOTS[action] or (not self.Stale and mine:GetAttribute("ReleasedShot") == false)) then
        self.Started = true
        self.Misses = 0
        self.GoneAt = nil
        self.IdleAt = nil
        if not real then
            self.Left = true
        end
        return
    end
    if real then
        self.GoneAt = nil
        if self.Left then
            self.Last = math.min(self.Last, now - COOLDOWN)
            self:clear()
            return
        end
        if mine and self:dead(now, mine) then
            if green.Own == true and green.Press ~= nil and green.Shot == nil then
                green:settle()
            end
            self.Misses = math.min(self.Misses + 1, DEAD_STEPS)
            self.Last = now - COOLDOWN + RETRY * 2 ^ (self.Misses - 1)
            self:clear()
            return
        end
        if now - self.Last >= COOLDOWN then
            self:clear()
        end
        return
    end
    if self.Started then
        self.Left = true
    end
    self.IdleAt = nil
    self.GoneAt = self.GoneAt or now
    if now - self.GoneAt >= GONE then
        if self.Started then
            self.Last = math.min(self.Last, now - COOLDOWN)
        end
        self:clear()
    end
end

local function grounded(mine: any, root: any): boolean
    local humanoid = Court.humanoid(mine)
    if humanoid and humanoid.FloorMaterial == Enum.Material.Air and math.abs(root.AssemblyLinearVelocity.Y) > 2 then
        return false
    end
    return true
end

function AutoShoot.reset(self: any)
    self.Since = nil
    self.GroundAt = nil
    self.StillAt = nil
    self.Landed = false
    self.Hot = false
end

function AutoShoot.step(self: any, now: number)
    local read = self.Read
    if read("AutoShoot") ~= true or read("AutoGreen") ~= true then
        self:reset()
        self:clear()
        self.Misses = 0
        return
    end
    local mine, root = Court.Mine, Court.Root
    local real = mine ~= nil and carrying(mine)
    self:latch(now, mine, real)
    if not mine or not root or not real or self.Fired then
        self:reset()
        if not real then
            self.Misses = 0
        end
        return
    end
    local limit = (tonumber(read("MaxContest")) or 35) / 100
    local ignore = self.AutoGreen:ignore()
    local value = 0
    local was = self.Hot == true
    self.Hot = false
    if limit < 1 then
        local contest = self.Contest
        value = (if contest then contest:estimate(root, RELEASE + Court.Ping) else 0) * (1 - ignore)
        self.Hot = value > limit
    end
    if not self.Since then
        self.Since = now
        self.Jitter = random:NextNumber(-JITTER, JITTER)
    end
    if not grounded(mine, root) then
        self.GroundAt = nil
        self.Landed = true
        return
    end
    if not self.GroundAt then
        self.GroundAt = now
    end
    local pause = math.max(0, tonumber(read("ShootDelay")) or 300)
    local hold = pause * (1 + self.Jitter)
    local settle = if self.Landed then math.min(SETTLE, pause / 1000) else 0
    if now - self.Last < COOLDOWN or now - self.Since < hold / 1000 or now - self.GroundAt < settle then
        return
    end
    local action = Court.Action
    if action == nil then
        action = ""
    end
    if type(action) ~= "string" then
        return
    end
    local stunned = Court.stunned(mine)
    if stunned then
        if not SHAKEN[action] then
            return
        end
    elseif not READY[action] then
        return
    end
    if Court.walking(mine) or now - Court.WalkAt < Court.GRACE then
        return
    end
    if read("PlantedShot") == true then
        local part = Court.proxy()
        local velocity = if part then part.AssemblyLinearVelocity else root.AssemblyLinearVelocity
        if Court.flat(velocity).Magnitude > 2 or Court.steering(mine) then
            self.StillAt = nil
            return
        end
        self.StillAt = self.StillAt or now
        if now - self.StillAt < math.min(STILL, pause / 1000) then
            return
        end
    end
    local range = tonumber(read("ShootRange")) or 24
    local defense = self.Defense
    local rim, distance = target(root, range, if defense then defense:attackRim() else nil)
    if not rim then
        return
    end
    local dunk = self.AutoDunk
    if dunk and read("AutoDunk") == true and dunk:claims(distance) then
        return
    end
    if distance < (tonumber(read("MinShot")) or 0) or distance > math.min(range, tonumber(read("MaxShot")) or 120) then
        return
    end
    if distance <= LAYUP_RANGE then
        local ahead, aside = Court.frontOf(rim, root.Position)
        if ahead and ahead < FRONT_CONE * math.sqrt(ahead * ahead + aside * aside) then
            return
        end
    end
    if read("OpenOnly") == true and Court.nearestFoe(root.Position) <= (tonumber(read("OpenRange")) or 6) * (1 - ignore) then
        return
    end
    if limit < 1 and (self.Hot or was) then
        return
    end
    if self.AutoGreen:begin(false) then
        self.Last = now
        self.Fired = true
        self.Started = false
        self.Left = false
        self.GoneAt = nil
        self.PressAt = now
        self.IdleAt = nil
        self.Stale = mine:GetAttribute("ReleasedShot") == false
    else
        self.Last = now - COOLDOWN + RETRY
    end
end

return AutoShoot
end
modules["ballmagnet"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Drive: typeof(require("./drive")) = import("drive")

local BallMagnet = {}
BallMagnet.__index = BallMagnet

local BUSY: { [string]: boolean } = { Passing = true, CatchingPass = true, AwaitingPass = true, PassTransition = true, CatchingLob = true, Shooting = true, Inbounding = true, Gathering = true }
local SPRINT_BONUS = 3.35
local SLOW = 6

function BallMagnet.new(read: (string) -> any): any
    return setmetatable({ Read = read, Chasing = false, LastBusy = -math.huge, LastLive = -math.huge }, BallMagnet)
end

local function busy(action: any): boolean
    if type(action) ~= "string" then
        return false
    end
    return BUSY[action] == true or string.find(action, "Inbound", 1, true) ~= nil
end

local function inFlight(): boolean
    if busy(Court.Action) then
        return true
    end
    local chars = Court.Chars
    for index = 1, Court.Count do
        if busy(chars[index]:GetAttribute("Action")) then
            return true
        end
    end
    return false
end

function BallMagnet.stop(self: any)
    if self.Chasing then
        self.Chasing = false
        Drive.clear("Magnet")
    end
end

function BallMagnet.step(self: any, now: number)
    if self.Read("BallMagnet") ~= true then
        self:stop()
        return
    end
    local mine, root = Court.Mine, Court.Root
    if not mine or not root then
        self:stop()
        return
    end
    if inFlight() then
        self.LastBusy = now
    end
    local action = Court.Action
    if Court.HasBall or Court.TeamBall or Court.FoeBall or Court.Dead or Court.Stopped or Court.HandsOff or now - self.LastBusy < 2 or (action ~= "" and action ~= nil) or not Court.free(mine) then
        self:stop()
        return
    end
    local ball = Court.ball()
    if not ball then
        self:stop()
        return
    end
    local here: Vector3 = root.Position
    local where: Vector3 = ball.Position
    local velocity: Vector3 = Court.velocity(ball)
    if velocity.Magnitude < 1 and not self.Chasing and now - self.LastLive > 1.5 then
        return
    end
    if velocity.Magnitude >= 1 then
        self.LastLive = now
    end
    local height = if self.Chasing then 6 else 4
    local fast = if self.Chasing then 30 else 22
    local distance = (where - here).Magnitude
    if distance > (self.Read("MagnetRange") or 12) or where.Y - here.Y > height or velocity.Magnitude > fast then
        self:stop()
        return
    end
    local drift = Vector3.new(velocity.X, 0, velocity.Z)
    local rolling = drift.Magnitude
    if rolling > SLOW then
        local toMe = Vector3.new(here.X - where.X, 0, here.Z - where.Z)
        if toMe.Magnitude >= 0.5 and drift:Dot(toMe.Unit) < rolling * 0.4 then
            self:stop()
            return
        end
    end
    local walk = mine:GetAttribute("WalkSpeed")
    local speed = math.clamp(if type(walk) == "number" then walk else 14, 8, 17)
    if distance > 6 and mine:GetAttribute("Sprinting") == true then
        speed += SPRINT_BONUS
    end
    self.Chasing = true
    Drive.set("Magnet", Vector3.new(where.X + velocity.X * 0.15, here.Y, where.Z + velocity.Z * 0.15), speed, true, false)
end

function BallMagnet.shutdown(self: any)
    self:stop()
end

return BallMagnet
end
modules["changelog"] = function(...)

local Changelog = {}

Changelog.VERSION = "1.2.4"
Changelog.DATE = "November 27, 2026"

type Group = { Mode: string, Added: { string }?, Changed: { string }?, Removed: { string }?, Fixed: { string }? }

Changelog.GROUPS = {
    {
        Mode = "General",
        Added = {
            "Added Mobile Move Buttons",
            "Added Dribble Enhancer",
            "Added Max Movement Stats",
            "Added full Controller support",
            "Auto Dribble Moves picks random moves you enable (so it's not always the same and obvious, like a shuffle)",
        },
        Changed = {
            "Fully reworked auto guard",
            "Fully reworked auto block",
            "Fully changed all presets (better now but still use as a base to your own)",
            "Fixed some potential crashing issues",
            "Fixed potential first shot not greening issue",
            "Fixed pump fake",
            "Fixed dribble glide",
            "Fixed some meters not working fully",
            "Auto Green Improved for automatic adapting to ping",
            "Multiple Loader Improvements and should work on more executors now",
            "Small speed and memory improvements with the UI and pb script",
        },
    },
} :: { Group }

Changelog.HISTORY = {
    {
        Version = "1.2.3",
        Date = "November 20, 2026",
        Lines = { "Performance Improvements" },
    },
    {
        Version = "1.2.2",
        Date = "November 17, 2026",
        Groups = {
            {
                Mode = "General",
                Added = {
                    "Added Auto Ping Compensation, no more release timing guessing",
                    "Added support for a hidden shot meter",
                    "Added Planted Shot, Auto Shoot only shoots while you stand still",
                    "Added Ignore Contest for Auto Shoot, how much defenders are ignored",
                    "Added Auto and Anti Ankle Break",
                    "Added Halo Spin and big man combos",
                    "Added new Move Keys",
                    "Added On/Off keys for Auto Green, Guard, Steal, Block and Dunk",
                    "Added Auto Take Spot and Auto Queue, Auto Queue walks you back to the pad and retries",
                    "Added Share Config codes",
                    "Added Blacktop 1s",
                    "Added Slide and Big Man presets",
                    "Added Glide Strength and Length sliders",
                    "Added a first launch popup that shows the hide and show key",
                    "Added notes on settings that use another card",
                },
                Changed = {
                    "Reworked visuals",
                    "Reworked Tap To Shoot, it is one tap now",
                    "Reworked Auto Guard, steals on moving players",
                    "Reworked Contest, ignores defenders behind or beside you",
                    "Reworked Glides, they never pin you anymore",
                    "Reworked Anti Ankle, now a toggle inside Auto Guard",
                    "Improved move direction on mobile",
                },
                Fixed = {
                    "Fixed visuals",
                    "Fixed reverse and clutch layups on a quick tap of E or Space",
                    "Fixed pump fakes instead of shots, a short press now greens",
                    "Fixed Auto Green shooting by itself after a block press",
                    "Fixed Auto Dunk not timed",
                    "Fixed Auto Shoot ignoring Only When Open",
                    "Fixed manual shots losing Auto Green while Auto Shoot is on",
                    "Fixed early release when a defender closes in after the press",
                    "Fixed Gather Glide carrying you through the rim",
                    "Fixed Auto Dunk sprinting without a dunk",
                    "Fixed Halo Spin pauses and dropped moves",
                    "Fixed Full Speed learning a wrong speed after dribble moves",
                    "Fixed players on other courts counted as defenders",
                    "Fixed Auto Take Spot spamming joins and picking Squad pads",
                    "Fixed Move With Him dropping the guard on close out",
                    "Fixed shot timing drifting between sessions",
                    "Fixed script not starting on Delta mobile",
                    "Fixed show UI button missing on mobile devices",
                },
            },
        },
    },
    {
        Version = "1.2",
        Date = "November 10, 2026",
        Groups = {
            {
                Mode = "General",
                Added = {
                    "Added Presets, Casual, Legit and Full",
                    "Added Auto Dunk, runs you to the rim and dunks for you",
                    "Added Dunk support for Auto Green",
                    "Added Shot Contest, shows how open your shot is",
                    "Added Max Contest for Auto Shoot, it waits for an open shot",
                    "Added Move Keys, your own key for every dribble move",
                    "Added Play Combo, plays the combo once per key press",
                    "Added Guard Only When Facing for Auto Guard",
                    "Added Dribble Moves When Guarded",
                    "Added separate settings for every glide",
                    "Added stamina and ball handler to the ESP",
                },
                Changed = {
                    "Reworked Auto Green, now press to green and works on more executors",
                    "Reworked Auto Guard, moves you with W A S D and keeps a gap",
                    "Reworked Move With Him, closes out and slides with your man",
                    "Reworked Auto Block, faster and ignores pump fakes",
                    "Reworked Auto Shoot, Auto Pass and Auto Dunk, they pick better moments",
                    "Reworked Glides, each one follows its own move",
                    "Reworked court visuals, ESP and the menu",
                },
                Removed = {
                    "Removed Stamina Lock, the server keeps its own stamina",
                    "Removed Tap Rescue, a quick tap of E stays a pump fake",
                    "Removed Shot Stats and Meter Overlay",
                },
                Fixed = {
                    "Fixed Auto Shoot shooting from your own half or while contested",
                    "Fixed Auto Guard not walking to the player and stopping every possession",
                    "Fixed Auto Steal in the tutorial",
                    "Fixed Shot Glide doing nothing on a running shot",
                    "Fixed fake shot into step back shooting",
                    "Fixed layup jelly",
                    "Fixed freezing after a foul or dead ball",
                    "Fixed low FPS with the court visuals and ESP on",
                },
            },
        },
    },
    {
        Version = "1",
        Date = "November 4, 2026",
        Groups = {
            {
                Mode = "General",
                Added = {
                    "Released",
                },
            },
            {
                Mode = "Offense",
                Added = {
                    "Auto Green",
                    "Auto Shoot",
                    "Auto Pass To Teammates",
                    "Auto Dribble when Guarded",
                },
            },
            {
                Mode = "Defense",
                Added = {
                    "Auto Steal",
                    "Auto Guard",
                    "Auto Block",
                    "Auto Rebound",
                    "Ball Magnet",
                },
            },
            {
                Mode = "Player",
                Added = {
                    "Always Sprint",
                    "Custom Walkspeed",
                    "No Stun",
                    "No Debounce",
                    "No Cold Zone",
                },
            },
            {
                Mode = "Visuals",
                Added = {
                    "Visuals for features, players and court parts",
                },
            },
        },
    },
} :: { { Version: string, Date: string, Lines: { string }?, Groups: { Group }? } }

Changelog.CLOSING = "please join the discord server c:"

Changelog.OPEN = "General"

return Changelog
end
modules["combo"] = function(...)

local import: (string) -> any = ...
local Config: typeof(require("./config")) = import("config")
local Court: typeof(require("./court")) = import("court")

local Combo = {}
Combo.__index = Combo

local INPUTS = Config.MOVE_INPUTS

local START = 0.45
local GAP_MIN = 0.06
local GAP_MAX = 0.14
local REST = 0.4
local RIM_CLEAR = 24
local ONCE_WAIT = 1.2

local random = Random.new()

function Combo.new(read: (string) -> any, set: ((string, any) -> ())?): any
    return setmetatable({ Read = read, Set = set, Index = 0, WaitUntil = 0, Seen = true, Done = false, FreeAt = nil :: number?, Rest = false, Gap = GAP_MIN, Once = nil :: number? }, Combo)
end

function Combo.reset(self: any)
    self.Index = 0
    self.Rest = false
    self.FreeAt = nil
end

function Combo.playOnce(self: any)
    self.Once = os.clock()
    self.Done = false
    self:reset()
end

function Combo.finish(self: any)
    self.Done = false
    self:reset()
    if self.Once then
        self.Once = nil
        return
    end
    local set = self.Set
    if set then
        pcall(set, "DribbleCombo", false)
    end
end

function Combo.step(self: any, now: number)
    local read = self.Read
    local mine, root = Court.Mine, Court.Root
    local once: number? = self.Once
    local looping = read("DribbleCombo") == true
    if not looping and not once then
        self.Done = false
        self:reset()
        return
    end
    local function stop()
        if self.Done then
            self:finish()
        end
        self:reset()
        if once and self.Index == 0 and now - once > ONCE_WAIT then
            self.Once = nil
        end
    end
    if not mine or not root or not Court.HasBall then
        stop()
        return
    end
    local here: Vector3 = root.Position
    local rimDistance = Court.rimDistance(here)
    if rimDistance and rimDistance < RIM_CLEAR then
        stop()
        return
    end
    if not once and read("ComboGuarded") == true and Court.nearestFoe(here) > (read("DribbleRange") or 7) then
        stop()
        return
    end
    local action = Court.Action
    if action ~= "" and action ~= nil then
        self.Seen = true
        self.FreeAt = nil
        return
    end
    if mine:GetAttribute("CanMove") == false or mine:GetAttribute("Debounce") == true or mine:GetAttribute("Stunned") == true or Court.HandsOff then
        return
    end
    if not self.Seen and now < self.WaitUntil then
        return
    end
    if self.Done and (once or read("ComboOnce") == true) then
        self:finish()
        return
    end
    local free: number = self.FreeAt or now
    self.FreeAt = free
    if now - free < math.max(0, (if self.Rest then REST else self.Gap) - Court.Ping) then
        return
    end
    local remote = Court.input("Dribble")
    if not remote then
        return
    end
    local chain = Config.COMBOS[read("ComboMoves")] or Config.COMBOS[Config.COMBO_NAMES[1]]
    if not self.Seen and self.Index > 0 and (self.Retried or 0) < 1 then
        self.Index -= 1
        self.Retried = (self.Retried or 0) + 1
    else
        self.Retried = 0
    end
    self.Index = self.Index % #chain + 1
    self.Rest = self.Index == #chain
    if self.Rest and (once or read("ComboOnce") == true) then
        self.Done = true
    end
    local keys = INPUTS[chain[self.Index]]
    self.Gap = GAP_MIN + random:NextNumber() * (GAP_MAX - GAP_MIN)
    self.Seen = false
    self.WaitUntil = now + START
    self.FreeAt = nil
    if not keys then
        return
    end
    if read("ComboInbounds") == true and Court.backsOut(root, chain[self.Index], if mine:GetAttribute("Hand") == "L" then "L" else "R") then
        self.Seen = true
        return
    end
    local sprint = Court.sprintHeld() or mine:GetAttribute("Sprinting") == true
    Court.send(remote, keys[if mine:GetAttribute("Hand") == "L" then "L" else "R"], sprint, Court.heading() or Vector3.zero)
end

return Combo
end
modules["config"] = function(...)

local Config = {}

Config.PEAKS = {
    Arrow = -0.952,
    Bat = -0.99,
    Diamond = -0.914,
    Funnel = -0.983,
    Funnel2 = -0.985,
    Hoop = -0.982,
    Pill = -0.982,
    Roblox = -0.914,
    Tube = -0.914,
    Rocket = -0.91,
    Vertical = -1.48,
} :: { [string]: number }

Config.GUARD_BALL = "Ball Handler"
Config.GUARD_NEAREST = "Nearest Player"
Config.GUARD_TARGETS = { Config.GUARD_BALL, Config.GUARD_NEAREST }


Config.COMBO_NAMES = {
    "Cross Tween", "Hesi Cross", "Behind Back Spin", "Double Cross Snatch", "Breakdown Stepback", "Half Spin Cross",
    "Halo Spin", "Double Behind Snatch", "Signature Combo", "Big Drop Step", "Big Spin Out", "Big Face Up",
}
Config.COMBOS = {
    ["Cross Tween"] = { "Crossover", "Tween", "Crossover" },
    ["Hesi Cross"] = { "Hesitation", "Crossover", "Hesitation" },
    ["Behind Back Spin"] = { "BehindBack", "Spin" },
    ["Double Cross Snatch"] = { "DoubleCrossover", "SnatchBack" },
    ["Breakdown Stepback"] = { "Breakdown", "Crossover", "StepBack" },
    ["Half Spin Cross"] = { "HalfSpin", "Crossover" },
    ["Halo Spin"] = { "BehindBack", "HalfSpin", "Spin" },
    ["Double Behind Snatch"] = { "DoubleBehindBack", "SnatchBack" },
    ["Signature Combo"] = { "Combo" },
    ["Big Drop Step"] = { "Hesitation", "HalfSpin", "StepBack" },
    ["Big Spin Out"] = { "Crossover", "Spin", "SnatchBack" },
    ["Big Face Up"] = { "Breakdown", "Hesitation", "DoubleCrossover" },
} :: { [string]: { string } }

Config.MOVE_INPUTS = {
    Crossover = { R = "Z", L = "C" },
    Hesitation = { R = "C", L = "Z" },
    Tween = { R = "ZZ", L = "CC" },
    DoubleCrossover = { R = "CC", L = "ZZ" },
    BehindBack = { R = "CX", L = "ZX" },
    Spin = { R = "CXZ", L = "ZXC" },
    StepBack = { R = "X", L = "X" },
    SnatchBack = { R = "XX", L = "XX" },
    HalfSpin = { R = "V", L = "V" },
    Breakdown = { R = "VC", L = "VZ" },
    DoubleBehindBack = { R = "XC", L = "XZ" },
    Combo = { R = "VV", L = "VV" },
    SwitchHand = { R = "H", L = "H" },
} :: { [string]: { [string]: string } }

Config.MOVE_KEYS = {
    { "Crossover", "Crossover" },
    { "Hesitation", "Hesitation" },
    { "Tween", "Tween" },
    { "Double Cross", "DoubleCrossover" },
    { "Behind Back", "BehindBack" },
    { "Spin", "Spin" },
    { "Step Back", "StepBack" },
    { "Snatch Back", "SnatchBack" },
    { "Half Spin", "HalfSpin" },
    { "Breakdown", "Breakdown" },
    { "Double Behind", "DoubleBehindBack" },
    { "Signature", "Combo" },
    { "Switch Hand", "SwitchHand" },
} :: { { string } }


Config.DUNK_BOTH = "Both"
Config.DUNK_DRIVING = "Driving Only"
Config.DUNK_STANDING = "Standing Only"
Config.DUNK_TYPES = { Config.DUNK_BOTH, Config.DUNK_DRIVING, Config.DUNK_STANDING }

Config.CONTEST_STYLES = { "Percent", "Bar" }
Config.CONTEST_COLORS = { "Contest Colors", "Custom" }

Config.TIMINGS = { "Very Early", "Early", "Slightly Early", "Good", "Perfect", "Slightly Late", "Late", "Very Late" }

Config.PARENT = {
    OpenShotGlow = "OpenShot", OpenShotNumber = "OpenShot", OpenShotBall = "OpenShot",
    ContestWho = "OpenShot", ContestFoeMark = "OpenShot",
    OpenOnly = "AutoShoot",
    DunkMove = "AutoDunk", DunkOpenOnly = "AutoDunk",
    GuardMove = "AutoGuard", GuardFacing = "AutoGuard",
    StealFacing = "AutoSteal", AvoidFouls = "AutoSteal",
    ReadFakes = "AutoBlock", BlockStep = "AutoBlock",
    BallMagnet = "AutoRebound",
    BlockDribbleKeys = "MoveKeys",
    PadSize = "MovePad", PadOpacity = "MovePad", PadMoveAll = "MovePad",
    ComboOnce = "DribbleCombo", ComboGuarded = "DribbleCombo",
    TapShoot = "AutoGreen", AutoCalibrate = "AutoGreen", RimFront = "AutoGreen", NotifyRelease = "AutoGreen", SafeMode = "AutoGreen",
    AutoPing = "AutoGreen", PlantedShot = "AutoShoot",
    StealAlways = "AutoSteal",
    AntiAnkle = "AutoGuard",
    EspTeam = "Esp", EspStamina = "Esp", EspBallOnly = "Esp",
    HideEveryone = "HideName", HideRemove = "HideName",
    MaxAcceleration = "MaxStats", MaxBallHandle = "MaxStats", MaxLateral = "MaxStats",
} ::{ [string]: string }

Config.DEFAULTS = {
    AutoGreen = false,
    GreenOffset = 0,
    PingComp = 100,
    AutoCalibrate = true,
    SafeMode = false,
    TapShoot = false,
    LayupGreen = true,
    RimFront = true,
    NotifyRelease = false,
    PerfectChance = 100,
    OpenOnly = false,
    OpenRange = 6,
    MaxContest = 35,
    MinShot = 0,
    MaxShot = 120,
    AutoShoot = false,
    AutoDunk = false,
    DunkRange = 30,
    DunkType = "Both",
    DunkMove = false,
    DunkOpenOnly = false,
    ShootRange = 24,
    ShootDelay = 300,
    AutoSteal = false,
    StealRange = 8,
    AutoGuard = false,
    GuardRange = 16,
    GuardTarget = "Ball Handler",
    GuardMove = false,
    GuardFacing = false,
    GuardPredict = 60,
    GuardDelay = 200,
    ReadFakes = true,
    StealFacing = true,
    AvoidFouls = true,
    AlwaysSprint = false,
    CustomSpeed = false,
    WalkSpeed = 16,
    NoStun = false,
    NoDebounce = false,
    NoCold = false,
    ThreePointLine = false,
    DunkZones = false,
    RangeViz = false,
    ShotRangeViz = false,
    ShotColor = Color3.fromRGB(255, 255, 255),
    StealColor = Color3.fromRGB(255, 90, 90),
    GuardColor = Color3.fromRGB(90, 160, 255),
    BlockColor = Color3.fromRGB(255, 200, 70),
    FullSpeed = false,
    AutoBlock = false,
    BlockRange = 10,
    BlockDelay = 0,
    BlockStep = true,
    AutoRebound = false,
    ReboundRange = 8,
    BallMagnet = false,
    MagnetRange = 12,
    AutoPass = false,
    PassPressure = 6,
    AutoDribble = false,
    DribbleRange = 7,
    StayInbounds = false,
    DribbleCombo = false,
    ComboMoves = "Cross Tween",
    ComboGuarded = true,
    ComboInbounds = false,
    DribbleGlide = false,
    GatherGlide = false,
    ShotGlide = false,
    DribbleGlideSpeed = 10,
    DribbleGlideTime = 350,
    DribbleGlideStrength = 30,
    DribbleEnhancer = false,
    DribbleEnhancerAmount = 0.02,
    GatherGlideSpeed = 14,
    GatherGlideTime = 500,
    GatherGlideStrength = 100,
    ShotGlideSpeed = 10,
    ShotGlideTime = 440,
    ShotGlideStrength = 60,
    ComboOnce = true,
    MoveKeys = false,
    BlockDribbleKeys = false,
    MovePad = false,
    PadSize = 100,
    PadOpacity = 85,
    PadMoveAll = false,
    PadX = 0.74,
    PadY = 0.42,
    OpenShot = false,
    OpenShotGlow = true,
    OpenShotNumber = false,
    HideName = false,
    HideEveryone = false,
    HideRemove = false,
    HideText = "",
    ContestStyle = "Percent",
    ContestWho = true,
    ContestFoeMark = false,
    ContestTextSize = 13,
    ContestHeight = 4.2,
    ContestColorMode = "Contest Colors",
    ContestLabelColor = Color3.fromRGB(255, 255, 255),
    ContestViewRange = 120,
    ContestOpacity = 0.85,
    GlowStrength = 60,
    OpenShotBall = true,
    ContestRange = 6,
    InfStamina = false,
    Esp = false,
    EspTeam = false,
    EspStamina = true,
    EspBallOnly = false,
    EspDistance = 300,
    EspTextSize = 13,
    EspBackground = 0.2,
    ColorEnemy = Color3.fromRGB(255, 105, 105),
    ColorTeam = Color3.fromRGB(105, 235, 135),
    ColorHolder = Color3.fromRGB(255, 215, 80),
    ColorBackground = Color3.fromRGB(16, 16, 22),
    AutoPing = true,
    IgnoreContest = 0,
    PlantedShot = false,
    StealAlways = false,
    AutoAnkle = false,
    AntiAnkle = false,
    AutoSpot = false,
    AutoQueue = false,
    MaxStats = false,
    MaxAcceleration = true,
    MaxBallHandle = true,
    MaxLateral = true,
} ::{ [string]: any }

Config.AUTO_MOVES_ON = { Crossover = true, Hesitation = true }

Config.PAD_MOVES = { { "Run Combo", "RunCombo" } } :: { { string } }
Config.PAD_ON = { RunCombo = true, Spin = true, BehindBack = true, StepBack = true } :: { [string]: boolean }

for _, entry in Config.MOVE_KEYS do
    table.insert(Config.PAD_MOVES, entry)
end

for _, entry in Config.PAD_MOVES do
    local flag = "PadMove" .. entry[2]
    Config.PARENT[flag] = "MovePad"
    Config.DEFAULTS[flag] = Config.PAD_ON[entry[2]] == true
    Config.DEFAULTS["PadPos" .. entry[2] .. "X"] = -1
    Config.DEFAULTS["PadPos" .. entry[2] .. "Y"] = -1
end

for _, entry in Config.MOVE_KEYS do
    local flag = "AutoMove" .. entry[2]
    Config.PARENT[flag] = "AutoDribble"
    Config.DEFAULTS[flag] = Config.AUTO_MOVES_ON[entry[2]] == true
end

Config.CHOICES = {
    GuardTarget = Config.GUARD_TARGETS,
    DunkType = Config.DUNK_TYPES,
    ContestStyle = Config.CONTEST_STYLES,
    ContestColorMode = Config.CONTEST_COLORS,
    ComboMoves = Config.COMBO_NAMES,
} :: { [string]: { string } }

return Config
end
modules["contest"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Env: typeof(require("./env")) = import("env")

local Contest = {}
Contest.__index = Contest

local OPEN = Color3.fromRGB(70, 230, 110)
local CLOSE = Color3.fromRGB(255, 200, 70)
local TIGHT = Color3.fromRGB(255, 80, 80)
local EASE = 10
local FADE = 6
local FILL = 0.84
local OUTLINE = 0.3
local OPEN_BELOW = 0.35
local COMMIT: { [string]: number } = { Blocking = 1.75, Jumping = 1.1, Stealing = 1.1, Pushing = 0.6, Diving = 1.4, Fouled = 1.2 }
local REACH: { [string]: number } = { Stealing = 0.2 }
local AIRBORNE: { [string]: boolean } = { Blocking = true, Jumping = true }
local RESIDUAL = 0.4
local STUN_SPAN = 0.4
local RECOVER = 0.25
local RELEASE = 0.6
local TOUCH_RANGE = 3.5
local TOUCH = 0.85
local REACT = 11
local LEVEL = 0.5
local SPRINT = 3.35
local FALLBACK_SPEED = 12
local BLOCK_REACH = 2.5
local REACT_IDLE = 0.6
local CLOSING = 3
local BLOCK_AHEAD = 2

local function arrives(character: any, offset: Vector3, ahead: Vector3, approach: number, budget: number): boolean
    local walk = tonumber(character:GetAttribute("WalkSpeed")) or FALLBACK_SPEED
    local speed = math.max(walk, 8) + SPRINT
    local wait = if approach >= CLOSING then 0 else REACT_IDLE
    local path = math.max((offset - ahead * BLOCK_AHEAD).Magnitude - BLOCK_REACH, 0)
    return wait + path / speed <= budget
end

local tracked: { [any]: { any } } = setmetatable({}, { __mode = "k" }) :: any

local function track(character: any, now: number): { any }
    local action = character:GetAttribute("Action")
    local stunned = Court.stunned(character)
    local entry = tracked[character]
    if not entry then
        entry = { action, now, stunned, now }
        tracked[character] = entry
        return entry
    end
    if entry[1] ~= action then
        entry[1] = action
        entry[2] = now
    end
    if entry[3] ~= stunned then
        entry[3] = stunned
        entry[4] = now
    end
    return entry
end

local function busyFor(character: any, now: number): (number, number)
    local entry = track(character, now)
    local action = entry[1]
    local residual = if type(action) == "string" and AIRBORNE[action] then 0 else RESIDUAL
    local span = if type(action) == "string" then COMMIT[action] else nil
    local left = 0
    if span then
        local elapsed = now - entry[2]
        if elapsed >= (REACH[action] or 0) then
            left = span - elapsed
        end
    end
    if entry[3] then
        left = math.max(left, STUN_SPAN + RECOVER - (now - entry[4]))
    end
    return left, residual
end

local function selfBusy(character: any, now: number): number
    local entry = track(character, now)
    if entry[3] and entry[1] ~= "Pushing" then
        return math.max(STUN_SPAN - (now - entry[4]), 0)
    end
    return 0
end

local function holder(): any?
    local hui = Env.gethui
    if hui then
        local ok, folder = pcall(hui)
        if ok and folder then
            return folder
        end
    end
    local ok, core = pcall(game.GetService, game, "CoreGui")
    return if ok then core else nil
end

local function mix(from: Color3, to: Color3, share: number): Color3
    return Color3.new(from.R + (to.R - from.R) * share, from.G + (to.G - from.G) * share, from.B + (to.B - from.B) * share)
end

function Contest.new(read: (string) -> any, autoGreen: any?): any
    return setmetatable({ Read = read, AutoGreen = autoGreen, Light = nil :: any, Color = OPEN, Glow = 0, Value = 0, Gap = math.huge, Open = true }, Contest)
end

function Contest.measure(self: any, root: any, lead: number?): (number, number)
    local range: number = self.Read("ContestRange") or 6
    local here: Vector3 = root.Position
    local mine = Court.Mine
    local rim: any = if mine then Court.goal(mine) else nil
    if not rim then
        local _, nearest = Court.rimDistance(here)
        rim = nearest
    end
    local toRim: Vector3? = nil
    if rim then
        local flat = Court.flat(rim.Position - here)
        toRim = if flat.Magnitude > 0.5 then flat.Unit else nil
    end
    local myLook = Court.flat(root.CFrame.LookVector)
    local ahead: Vector3? = toRim or (if myLook.Magnitude > 0.1 then myLook.Unit else nil)
    local worst, gap = 0, math.huge
    local who, whoRoot = nil, nil
    local now = Court.Now
    local need = Court.Ping + RELEASE + (if mine then selfBusy(mine, now) else 0)
    local roots, foe, chars = Court.Roots, Court.Foe, Court.Chars
    for index = 1, Court.Count do
        if foe[index] then
            local offset = Court.flat(roots[index].Position - here)
            local distance = offset.Magnitude
            if distance < gap then
                gap = distance
            end
            local left, residual = busyFor(chars[index], now)
            local scale = if left > need then residual else 1
            local behind = lead ~= nil and ahead ~= nil and offset:Dot(ahead) < -LEVEL
            if scale > 0 and not behind and distance - (lead or 0) * 20 < range * 1.5 + 2 then
                local away = if distance > 0.1 then offset / distance else Vector3.zero
                local theirRoot = roots[index]
                local motion = Court.Motion[index] or Court.flat(theirRoot.AssemblyLinearVelocity)
                local look = Court.flat(theirRoot.CFrame.LookVector)
                local toward = if look.Magnitude > 0.1 and distance > 0.1 then -look.Unit:Dot(away) else 0
                local closing = math.clamp(-motion:Dot(away), -6, if lead then 20 else 12)
                if lead then
                    closing = math.max(closing, REACT * math.max(toward, 0))
                end
                local effective = math.max(distance - closing * (lead or 0.15), 0)
                local closeness = math.clamp((range * 1.5 - effective) / range, 0, 1)
                local front = 0.6
                if ahead and distance > 0.1 then
                    local side = away:Dot(ahead)
                    front = math.clamp((side - 0.15) / 0.55, 0, 1)
                    if not lead and front > 0 and myLook.Magnitude > 0.1 and toRim then
                        local lookSide = away:Dot(myLook.Unit)
                        if lookSide < -0.2 then
                            front *= math.clamp((lookSide + 0.6) / 0.4, 0, 1)
                        end
                    end
                elseif distance <= 0.1 then
                    front = 1
                end
                local approach = if lead then -motion:Dot(away) else 0
                if lead and distance < TOUCH_RANGE then
                    front = math.max(front, TOUCH)
                end
                local facing = if look.Magnitude > 0.1 and distance > 0.1 then math.clamp(toward * 0.5 + 0.5, 0, 1) else 0.5
                local share = closeness * front * (0.6 + 0.4 * facing) * scale
                if lead and ahead and arrives(chars[index], offset, ahead, approach, lead) then
                    share = math.max(share, scale)
                end
                if share > worst then
                    worst = share
                    who, whoRoot = chars[index], theirRoot
                end
            end
        end
    end
    if not lead then
        self.Who, self.WhoRoot = who, whoRoot
    end
    return worst, gap
end

function Contest.estimate(self: any, root: any, lead: number?): number
    local value, gap = self:measure(root, lead)
    if not lead then
        self.Value, self.Gap = value, gap
    end
    return value
end

function Contest.clear(self: any)
    local light = self.Light
    if light then
        self.Light = nil
        pcall(light.Destroy, light)
    end
end

function Contest.shade(self: any): Color3
    if self.Open then
        return OPEN
    end
    return if self.Value < 0.65 then CLOSE else TIGHT
end

function Contest.step(self: any, now: number, dt: number)
    local read = self.Read
    local mine, root = Court.Mine, Court.Root
    local contestOn = read("OpenShot") == true
    if not mine or not root or not contestOn then
        if root and read("AutoShoot") == true then
            self:estimate(root)
        end
        self.Shown = false
        self.Glow = 0
        self:clear()
        return
    end
    local step = math.min(dt, 0.1)
    local value, gap = self:measure(root)
    self.Value, self.Gap = value, gap
    if self.Open then
        self.Open = value < OPEN_BELOW + 0.05
    else
        self.Open = value < OPEN_BELOW - 0.05
    end
    local ball = Court.HasBall
    local showing = contestOn and (read("OpenShotBall") ~= true or ball)
    self.Shown = showing
    local goal: Color3? = nil
    if showing and read("OpenShotGlow") == true then
        goal = self:shade()
    end
    self.Goal = goal
    if goal then
        self.Color = mix(self.Color, goal, 1 - math.exp(-EASE * step))
    end
    local strength = if goal then 1 else 0
    self.Glow += math.clamp(strength - self.Glow, -FADE * step, FADE * step)
    if self.Glow <= 0.005 then
        self:clear()
        return
    end
    local light = self.Light
    if (not light or light.Parent == nil or light.Adornee ~= mine) and now >= (self.RetryAt or 0) then
        self:clear()
        self.RetryAt = now + 2
        local ok, made = pcall(function(): any
            local item = Instance.new("Highlight")
            item.Name = "OpenShot"
            item.DepthMode = Enum.HighlightDepthMode.Occluded
            item.FillTransparency = 1
            item.OutlineTransparency = 1
            item.Adornee = mine
            item.Parent = holder() or mine
            return item
        end)
        light = if ok then made else nil
        self.Light = light
    end
    if light then
        local power = math.clamp((tonumber(self.Read("GlowStrength")) or 60) / 100, 0.05, 1)
        local glow = self.Glow * power
        light.FillColor = self.Color
        light.OutlineColor = self.Color
        light.FillTransparency = 1 - (1 - FILL) * glow
        light.OutlineTransparency = 1 - (1 - OUTLINE) * glow
    end
end

local function percentOf(value: number): string
    return math.floor(value * 100 + 0.5) .. "%"
end

local function wording(open: boolean, value: number): string
    if open then
        return "OPEN"
    end
    return if value < 0.65 then "CONTESTED" else "SMOTHERED"
end

local FOLLOW = 12
local LIFT_RATE = 4

local function lift(self: any, key: string, want: number, dt: number): number
    local alpha: number = self[key] or 0
    alpha += math.clamp(want - alpha, -LIFT_RATE * dt, LIFT_RATE * dt)
    self[key] = alpha
    return alpha
end

function Contest.draw(self: any, canvas: any, chip: any)
    local read = self.Read
    local now = os.clock()
    local dt = math.clamp(now - (self.DrawAt or now), 0, 0.1)
    self.DrawAt = now
    local root = Court.Root
    local height = tonumber(read("ContestHeight")) or 4.2
    local range = tonumber(read("ContestViewRange")) or 120
    local opacity = math.clamp(tonumber(read("ContestOpacity")) or 0.85, 0.1, 1)
    local labelOn = self.Shown and root ~= nil and canvas ~= nil and chip ~= nil and read("OpenShotNumber") == true
    local point: Vector2? = nil
    local want = 0
    if labelOn then
        local found, depth = canvas.project(root.Position + Vector3.new(0, height, 0))
        if found and type(depth) == "number" and depth > 0 and depth <= range then
            point, want = found, opacity
        end
    end
    local alpha = lift(self, "LabelAlpha", want, dt)
    local follow = 1 - math.exp(-FOLLOW * dt)
    self.Eased = (self.Eased or self.Value) + (self.Value - (self.Eased or self.Value)) * follow
    local custom: any = read("ContestLabelColor")
    local goal = if read("ContestColorMode") == "Custom" and typeof(custom) == "Color3" then custom else self:shade()
    self.Tone = if self.Tone then mix(self.Tone, goal, follow) else goal
    local scale = math.clamp(tonumber(read("ContestTextSize")) or 13, 8, 30) / 13
    local number = percentOf(self.Eased)
    local tone: Color3 = self.Tone
    if alpha > 0.01 and point and chip then
        local who = self.Who
        local runs = { { Text = number, Color = "Text" } }
        if read("ContestWho") == true and who and not self.Open then
            local ok, info = pcall(Court.identity, who)
            runs[2] = { Text = "by " .. tostring(if ok and info then info.Name else who.Name), Color = "Sub" }
        end
        self.LastPoint = point
        local shown = Vector2.new(point.X, point.Y - (1 - math.clamp(alpha / math.max(want, 0.1), 0, 1)) * 8)
        if read("ContestStyle") == "Bar" then
            chip("contest", shown, {}, alpha, scale, { Value = self.Eased, Color = tone, Only = true })
        else
            chip("contest", shown, { { { Text = wording(self.Open, self.Value), Color = tone } }, runs }, alpha, scale, nil)
        end
    end
    local theirs = self.WhoRoot
    local marking = labelOn and read("ContestFoeMark") == true and theirs ~= nil and not self.Open and theirs.Parent ~= nil
    local markPoint: Vector2? = nil
    local markWant = 0
    if marking then
        local found, depth = canvas.project(theirs.Position + Vector3.new(0, height, 0))
        if found and type(depth) == "number" and depth > 0 and depth <= range then
            markPoint, markWant = found, opacity
        end
    end
    local markAlpha = lift(self, "MarkAlpha", markWant, dt)
    if markAlpha > 0.01 and chip then
        local at = markPoint or self.MarkPoint
        if at then
            self.MarkPoint = at
            if read("ContestStyle") == "Bar" then
                chip("mark", at, {}, markAlpha, scale * 0.8, { Value = self.Eased, Color = tone, Only = true })
            else
                chip("mark", at, { { { Text = number, Color = tone } } }, markAlpha, scale * 0.8, nil)
            end
        end
    end
end

function Contest.shutdown(self: any)
    self.Shown = false
    self.Glow = 0
    self:clear()
end

return Contest
end
modules["court"] = function(...)

local import: (string) -> any = ...
local Env: typeof(require("./env")) = import("env")

local Court = {}

type Map = { [string]: any }

local players: any = game:GetService("Players")
local replicatedStorage: any = game:GetService("ReplicatedStorage")
local userInput: any = game:GetService("UserInputService")
local stats: any = game:GetService("Stats")

local MOVE_KEYS = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right }
local FAR_RIM = 30
local HOOK = "__PBShootHook"
local BALL_REACH = 6

Court.Now = 0
Court.Mine = nil :: any
Court.Root = nil :: any
Court.Action = nil :: any
Court.HasBall = false
Court.Count = 0
Court.Chars = {} :: { any }
Court.Roots = {} :: { any }
Court.Foe = {} :: { boolean }
Court.Carry = {} :: { boolean }
Court.TeamBall = false
Court.FoeBall = false
Court.Ping = 0.08
Court.PingSteady = 0.08
Court.Sending = 0
Court.Held = false
Court.Keys = false
Court.KeysOff = -math.huge
Court.Focused = true
Court.UserMoving = false
Court.Dead = false
Court.Forced = false
Court.HandsOff = false
Court.WalkAt = -math.huge
Court.FreeAt = -math.huge
Court.Foul = false
Court.Stopped = false
Court.StoppedAt = -math.huge
Court.Ball = {} :: { boolean }
Court.FoeHeld = false
Court.Motion = {} :: { Vector3 }

local function flat(vector: Vector3): Vector3
    return Vector3.new(vector.X, 0, vector.Z)
end

Court.flat = flat

local records: { [any]: Map } = setmetatable({}, { __mode = "k" }) :: any

local function record(character: any): Map
    local entry = records[character]
    if not entry then
        entry = {}
        records[character] = entry
    end
    return entry
end

local function track(character: any, root: any, now: number): Vector3
    local entry = record(character)
    local real = if root.Anchored then Vector3.zero else root.AssemblyLinearVelocity
    local position = root.Position
    local last: Vector3? = entry.Seen
    local at: number = entry.SeenAt or now
    local smooth: Vector3 = entry.Motion or Vector3.zero
    local dt = now - at
    if last and dt < 0.2 and (position - last).Magnitude < 0.01 then
        return if real.Magnitude > 0.5 then real else smooth
    end
    if last and dt > 0.01 and dt <= 0.5 then
        local step = (position - last) / dt
        if step.Magnitude > 120 then
            step = Vector3.zero
        end
        smooth = smooth:Lerp(step, math.min(dt * 12, 1))
        entry.Seen, entry.SeenAt = position, now
    elseif not last or dt > 0.5 then
        entry.Seen, entry.SeenAt = position, now
        smooth = Vector3.zero
    end
    entry.Motion = smooth
    return if real.Magnitude > 0.5 then real else smooth
end

function Court.velocity(part: any): Vector3
    return track(part, part, Court.Now)
end

function Court.root(character: any): any?
    local entry = record(character)
    local root = entry.Root
    if root and root.Parent == character then
        return root
    end
    root = character:FindFirstChild("HumanoidRootPart")
    if root and root:IsA("BasePart") then
        entry.Root = root
        return root
    end
    entry.Root = nil
    return nil
end

function Court.humanoid(character: any): any?
    local entry = record(character)
    local humanoid = entry.Humanoid
    if humanoid and humanoid.Parent == character then
        return humanoid
    end
    humanoid = character:FindFirstChildOfClass("Humanoid")
    entry.Humanoid = humanoid
    return humanoid
end

function Court.holds(character: any): boolean
    local entry = record(character)
    local inner = entry.Inner
    if not inner or not inner:IsDescendantOf(character) then
        local folder = character:FindFirstChild("Attributes")
        inner = if folder then folder:FindFirstChild("Basketball") else nil
        entry.Inner = inner
    end
    if inner and inner:IsA("ObjectValue") and inner.Value ~= nil then
        return true
    end
    local outer = entry.Outer
    if not outer or outer.Parent ~= character then
        outer = character:FindFirstChild("Basketball")
        entry.Outer = outer
    end
    if outer and outer:IsA("ObjectValue") and outer.Value ~= nil then
        return true
    end
    local carried = character:GetAttribute("Basketball")
    if carried ~= nil and carried ~= false and carried ~= "" then
        return true
    end
    return character:GetAttribute("TripleThreat") == true or character:GetAttribute("Action") == "Dribbling"
end

local function ballOf(value: any): any?
    if not value or not value:IsA("ObjectValue") then
        return nil
    end
    local ball = value.Value
    if ball and ball:IsA("Model") then
        ball = ball.PrimaryPart
    end
    return if ball and ball:IsA("BasePart") and ball:IsDescendantOf(workspace) then ball else nil
end

function Court.carries(character: any, root: any): boolean
    if not Court.holds(character) then
        return false
    end
    local entry = record(character)
    local ball = ballOf(entry.Inner) or ballOf(entry.Outer)
    if ball then
        return (ball.Position - root.Position).Magnitude <= BALL_REACH
    end
    local carried = character:GetAttribute("Basketball")
    if character:GetAttribute("Action") == "Dribbling" or (carried ~= nil and carried ~= false and carried ~= "") then
        return Court.ballNear(root.Position, BALL_REACH) ~= false
    end
    return false
end

function Court.stunned(character: any): boolean
    if character:GetAttribute("Action") == "Stunned" then
        return true
    end
    return character:GetAttribute("Stunned") == true and character:GetAttribute("CanMove") == false
end

function Court.free(character: any): boolean
    if Court.stunned(character) then
        return false
    end
    return character:GetAttribute("CanMove") ~= false or character:GetAttribute("Action") == "Dribbling"
end

local OWN_MOVES: { [string]: boolean } = {
    Dribbling = true, Shooting = true, Gathering = true, Dunking = true, ContactLayup = true, Layup = true, Passing = true,
    Stealing = true, Blocking = true, Jumping = true, Rebounding = true, CatchingPass = true, PassTransition = true,
    CatchingLob = true, AwaitingPass = true, Diving = true, Pushing = true, MovingShot = true,
}

function Court.forced(character: any): boolean
    if not character then
        return false
    end
    local action = character:GetAttribute("Action")
    if action == "Moving" or action == "Fouled" or action == "Inbounding" or action == "Stunned" then
        return true
    end
    if character:GetAttribute("CanMove") == false then
        return not (type(action) == "string" and OWN_MOVES[action])
    end
    return false
end

local WALKS: { [string]: boolean } = { Moving = true, Fouled = true, Inbounding = true }
local LIVE_ACTIONS: { [string]: boolean } = { Dribbling = true, BlowingBy = true, Stealing = true, Blocking = true, Passing = true, CatchingPass = true }

function Court.walking(character: any): boolean
    if not character then
        return false
    end
    local action = character:GetAttribute("Action")
    return type(action) == "string" and WALKS[action] == true
end

local GRACE = 0.5
Court.GRACE = GRACE

function Court.held(character: any): boolean
    if not character then
        return false
    end
    if Court.walking(character) or Court.stunned(character) then
        return true
    end
    return os.clock() - (Court.FreeAt or -math.huge) < GRACE
end

function Court.handsOff(character: any): boolean
    if not character then
        return false
    end
    return Court.forced(character) or Court.held(character)
end

local function gymBot(character: any): boolean
    return character:GetAttribute("GymAI") == true or character:GetAttribute("AITier") ~= nil or character:GetAttribute("PresetPlayer") ~= nil
end

function Court.bot(character: any): boolean
    return string.sub(character.Name, 1, 2) == "AI" or gymBot(character)
end

function Court.player(character: any): any?
    if Court.bot(character) then
        return nil
    end
    local ok, found = pcall(players.FindFirstChild, players, character.Name)
    return if ok and found and found:IsA("Player") then found else nil
end

function Court.identity(character: any): { [string]: any }
    local bot = Court.bot(character)
    local preset = character:GetAttribute("PresetPlayer")
    local owner = if bot then nil else Court.player(character)
    local id = character:GetAttribute("ReplicationId")
    if id == nil and owner then
        id = owner.UserId
    end
    return {
        Id = if id ~= nil then id else character,
        Name = if bot and type(preset) == "string" and preset ~= "" then preset else character.Name,
        Team = character:GetAttribute("Team"),
        TeamIndex = character:GetAttribute("TeamIndex"),
        Bot = bot,
        Player = owner,
    }
end

function Court.valid(character: any, mine: any?): boolean
    if character == mine or character.Name == "InvisCharacter" or not character:IsA("Model") then
        return false
    end
    if character:GetAttribute("TeamIndex") ~= nil then
        return true
    end
    return gymBot(character) and character:FindFirstChildOfClass("Humanoid") ~= nil
end

function Court.enemy(mine: any, character: any): boolean
    if character:GetAttribute("TeamIndex") ~= mine:GetAttribute("TeamIndex") then
        return true
    end
    local theirs = character:GetAttribute("Team")
    if gymBot(character) and character ~= mine then
        local own = mine:GetAttribute("Team")
        return theirs == nil or theirs == 0 or theirs ~= own
    end
    local own = mine:GetAttribute("Team")
    local side = mine:GetAttribute("TeamIndex")
    if type(side) == "number" and side > 0 and (own == nil or own == 0) then
        return false
    end
    return string.sub(character.Name, 1, 2) == "AI" and theirs ~= nil and theirs ~= own
end

local roster: { any } = {}
local rosterFolder: any = nil
local rosterLinks: { any } = {}
local nextSync = 0
local ROSTER_SYNC = 0.5

local function unbindRoster()
    for _, link in rosterLinks do
        pcall(link.Disconnect, link)
    end
    table.clear(rosterLinks)
    table.clear(roster)
    rosterFolder = nil
end

local function bindRoster(folder: any)
    unbindRoster()
    if not folder then
        return
    end
    rosterFolder = folder
    for _, child in folder:GetChildren() do
        table.insert(roster, child)
    end
    rosterLinks[1] = folder.ChildAdded:Connect(function(child: any)
        if not table.find(roster, child) then
            table.insert(roster, child)
        end
    end)
    rosterLinks[2] = folder.ChildRemoved:Connect(function(child: any)
        local index = table.find(roster, child)
        if index then
            local last = #roster
            roster[index] = roster[last]
            roster[last] = nil
        end
    end)
end

local function characters(now: number): any?
    local folder = rosterFolder
    if not folder or folder.Parent ~= workspace then
        folder = workspace:FindFirstChild("Characters")
        bindRoster(folder)
        nextSync = now + ROSTER_SYNC
        return folder
    end
    if now >= nextSync then
        nextSync = now + ROSTER_SYNC
        table.clear(roster)
        for _, child in folder:GetChildren() do
            table.insert(roster, child)
        end
    end
    return folder
end

function Court.mine(): any?
    local folder = rosterFolder
    if not folder or folder.Parent ~= workspace then
        folder = workspace:FindFirstChild("Characters")
    end
    local player = players.LocalPlayer
    if not folder or not player then
        return nil
    end
    return folder:FindFirstChild(player.Name)
end

local pingItem: any = nil
local nextPing = 0
local pingSeeded = false
local PING_SMOOTH = 0.2

local pingWindow: { number } = {}
local PING_WINDOW = 6

local steadyWindow: { number } = {}
local STEADY_WINDOW = 9
local steadySeeded = false

local function sampleSteady(value: number)
    local count = #steadyWindow
    if count > 0 and steadyWindow[count] == value then
        return
    end
    table.insert(steadyWindow, value)
    if #steadyWindow > STEADY_WINDOW then
        table.remove(steadyWindow, 1)
    end
    local sorted = table.clone(steadyWindow)
    table.sort(sorted)
    local size = #sorted
    local middle = if size % 2 == 1 then sorted[(size + 1) // 2] else (sorted[size // 2] + sorted[size // 2 + 1]) * 0.5
    if not steadySeeded then
        steadySeeded = true
        Court.PingSteady = middle
        return
    end
    local gap = middle - Court.PingSteady
    local gain = if math.abs(gap) > math.max(0.03, Court.PingSteady * 0.3) then 0.6 else 0.25
    Court.PingSteady += gap * gain
end

local function samplePing(value: number)
    local clamped = math.min(value, 0.6)
    sampleSteady(clamped)
    table.insert(pingWindow, clamped)
    if #pingWindow > PING_WINDOW then
        table.remove(pingWindow, 1)
    end
    local sorted = table.clone(pingWindow)
    table.sort(sorted)
    local half = math.ceil(#sorted / 2)
    local low = 0
    for index = 1, half do
        low += sorted[index]
    end
    low /= half
    if pingSeeded then
        Court.Ping += (low - Court.Ping) * PING_SMOOTH
    else
        pingSeeded = true
        Court.Ping = low
    end
end

local function dataPing(): number
    local item = pingItem
    if not item then
        item = stats.Network.ServerStatsItem["Data Ping"]
        pingItem = item
    end
    return item:GetValue()
end

local function networkPing(): number
    return players.LocalPlayer:GetNetworkPing()
end

local JOIN_PING = 30
local JOIN_SLACK = 0.035
local JOIN_OVER = 0.015
local joinUntil: number? = nil
local pingSettled = false

local function updatePing(now: number)
    if now < nextPing then
        return
    end
    nextPing = now + 0.25
    local ok, value = pcall(dataPing)
    local data: number? = if ok and type(value) == "number" and value == value and value > 0 then value / 1000 else nil
    if not data then
        pingItem = nil
    end
    local got, seconds = pcall(networkPing)
    local net: number? = if got and type(seconds) == "number" and seconds == seconds and seconds > 0 then seconds else nil
    if not pingSettled then
        local limit = joinUntil or now + JOIN_PING
        joinUntil = limit
        if not got or now >= limit or (data ~= nil and net ~= nil and data <= net + JOIN_SLACK) then
            pingSettled = true
        else
            if net then
                samplePing(net + JOIN_OVER)
            end
            return
        end
    end
    if data then
        samplePing(data)
    elseif net then
        samplePing(net * 2)
    end
end

local serviceFolder: any = nil
local inputs: { [string]: any } = {}

local function service(name: string): any?
    local aero = replicatedStorage:FindFirstChild("Aero")
    local remotes = if aero then aero:FindFirstChild("AeroRemoteServices") else nil
    return if remotes then remotes:FindFirstChild(name) else nil
end

Court.service = service

function Court.input(name: string): any?
    local remote = inputs[name]
    if remote and remote.Parent ~= nil then
        return remote
    end
    local folder = serviceFolder
    if not folder or folder.Parent == nil then
        folder = service("InputService")
        serviceFolder = folder
    end
    remote = if folder then folder:FindFirstChild(name) else nil
    inputs[name] = remote
    return remote
end

local function shotRelease(remote: any, first: any): boolean
    return remote.Name == "Shoot" and type(first) == "table" and rawget(first, "Shoot") == false
end

local function stanceRelease(remote: any, first: any): boolean
    return remote.Name == "HoldG" and type(first) == "table" and rawget(first, "HoldingG") == false
end

local function shotPress(remote: any, first: any): boolean
    if remote.Name ~= "Shoot" or type(first) ~= "table" or rawget(first, "Shoot") ~= true then
        return false
    end
    local mine = Court.Mine
    if not mine or Court.walking(mine) or mine:GetAttribute("Action") == "Stunned" then
        return false
    end
    return os.clock() - Court.WalkAt >= GRACE
end

Court.Closing = false

function Court.send(remote: any, ...: any): boolean
    if Court.HandsOff and not Court.Closing and not shotRelease(remote, (...)) and not shotPress(remote, (...)) and not stanceRelease(remote, (...)) then
        return false
    end
    Court.Sending += 1
    local ok = pcall(remote.FireServer, remote, ...)
    Court.Sending -= 1
    return ok
end

function Court.copied(name: string): any?
    local hook = Env.get(HOOK)
    if type(hook) ~= "table" then
        return nil
    end
    if name == "Sprint" and hook.SprintOn then
        return hook.SprintOn
    end
    local press = hook.Press
    return if type(press) == "table" then press[name] else nil
end

local learnedForm: { [string]: number } = {}
local tryForm: { [string]: number } = {}
local trials: { [string]: Map } = {}

function Court.fire(name: string, forms: { (any) -> ...any }, check: ((any) -> boolean)?, adapt: ((any, any) -> any)?, context: any): boolean
    if Court.HandsOff and not Court.Closing then
        return false
    end
    local remote = Court.input(name)
    if not remote then
        return false
    end
    local copied = Court.copied(name)
    if type(copied) == "table" then
        local args = if adapt then adapt(copied, context) else copied
        return Court.send(remote, table.unpack(args, 1, args.n or #args))
    end
    local index = learnedForm[name] or tryForm[name] or 1
    if index > #forms then
        index = 1
    end
    local sent = Court.send(remote, forms[index](context))
    if check and not learnedForm[name] then
        local trial = trials[name]
        if not trial then
            trial = {}
            trials[name] = trial
        end
        trial.Index = index
        trial.Count = #forms
        trial.Until = os.clock() + 0.6
        trial.Check = check
        trial.Context = context
        trial.Live = true
    end
    return sent
end

local function settleTrials(now: number)
    for name, trial in trials do
        if trial.Live then
            local ok, worked = pcall(trial.Check, trial.Context)
            if ok and worked == true then
                learnedForm[name] = trial.Index
                trial.Live = false
                trial.Context = nil
            elseif not ok or now >= trial.Until then
                tryForm[name] = trial.Index % trial.Count + 1
                trial.Live = false
                trial.Context = nil
            end
        end
    end
end

local virtualInput: any = nil
local virtualTried = false
local keyChannel = 0
local keyDead = false

local KEYS: { [string]: { any } } = {
    W = { Enum.KeyCode.W, 0x57 },
    A = { Enum.KeyCode.A, 0x41 },
    S = { Enum.KeyCode.S, 0x53 },
    D = { Enum.KeyCode.D, 0x44 },
}
local pressed: { [string]: boolean } = {}
local faking = 0
local keySentAt = -math.huge
local OWN_KEYS: { [any]: boolean } = { [Enum.KeyCode.W] = true, [Enum.KeyCode.A] = true, [Enum.KeyCode.S] = true, [Enum.KeyCode.D] = true }

local PAD_DEAD = 0.3
local PAD_ENGAGE = 0.5
local ECHO_WAIT = 0.5
local padTypes: { [any]: boolean } = {}
for index = 1, 8 do
    local ok, kind = pcall(function(): any
        return (Enum.UserInputType :: any)["Gamepad" .. index]
    end)
    if ok and kind then
        padTypes[kind] = true
    end
end
Court.Pad = false
Court.MenuPad = nil :: (() -> boolean)?
local padDevice: any = nil
local userStick = Vector2.zero
local sentStick: Vector2? = nil
local heldStick = Vector2.zero
local lastOurs = false
local echoed = false
local echoUntil: number? = nil
local stickDead = false
local drifted = false
local repeatAt: number? = nil
local REPEAT_GAP = 0.05

local function virtualKey(down: boolean, code: any)
    faking += 1
    local ok, problem = pcall(virtualInput.SendKeyEvent, virtualInput, down, code, false, game)
    faking -= 1
    if not ok then
        error(problem, 0)
    end
end

local function channel(): number
    if keyChannel ~= 0 then
        return keyChannel
    end
    if not virtualTried then
        virtualTried = true
        local ok, found = pcall(game.GetService, game, "VirtualInputManager")
        if ok and found then
            virtualInput = found
        end
    end
    if virtualInput then
        keyChannel = 1
    elseif Env.keypress and Env.keyrelease then
        keyChannel = 2
    end
    return keyChannel
end

local function send(name: string, down: boolean): boolean
    local entry = KEYS[name]
    local way = channel()
    keySentAt = os.clock()
    if way == 1 then
        if pcall(virtualKey, down, entry[1]) then
            return true
        end
        virtualInput = nil
        keyChannel = 0
        way = channel()
    end
    if way == 2 then
        if not down or Court.Focused then
            return (pcall(if down then Env.keypress else Env.keyrelease, entry[2]))
        end
        return false
    end
    keyDead = true
    return false
end

local holders: { [string]: { [string]: boolean } } = {}

local function padChannel(): boolean
    return Court.Pad and not stickDead and padDevice == Enum.UserInputType.Gamepad1 and channel() == 1
end

local function menuPad(): boolean
    local check = Court.MenuPad
    if type(check) ~= "function" then
        return false
    end
    local ok, live = pcall(check)
    return ok and live == true
end

local function axis(vector: Vector2)
    virtualInput:HandleGamepadAxisInput(0, Enum.KeyCode.Thumbstick1, vector.X, vector.Y, 0)
end

local sentLog: { { any } } = {}

local function sendStick(vector: Vector2): boolean
    sentStick = vector
    lastOurs = true
    drifted = false
    table.insert(sentLog, { vector, os.clock() })
    if #sentLog > 8 then
        table.remove(sentLog, 1)
    end
    return (pcall(axis, vector))
end

local function ours(stick: Vector2): boolean
    local now = os.clock()
    for index = #sentLog, 1, -1 do
        local entry = sentLog[index]
        if now - entry[2] > 0.5 then
            break
        end
        if (stick - entry[1]).Magnitude < 0.02 then
            return true
        end
    end
    return false
end

local function stickOf(wanted: { [string]: boolean }): Vector2
    local x = (if wanted.D then 1 else 0) - (if wanted.A then 1 else 0)
    local y = (if wanted.W then 1 else 0) - (if wanted.S then 1 else 0)
    local vector = Vector2.new(x, y)
    return if vector.Magnitude > 0 then vector.Unit else Vector2.zero
end

local function applyKeys()
    local wanted: { [string]: boolean } = {}
    for _, set in holders do
        for name, down in set do
            if down then
                wanted[name] = true
            end
        end
    end
    local pad = padChannel()
    if keyDead or Court.Forced or Court.HandsOff or not Court.Focused or userInput:GetFocusedTextBox() ~= nil then
        table.clear(wanted)
    elseif pad and menuPad() then
        table.clear(wanted)
    elseif not pad and userInput.KeyboardEnabled == false then
        table.clear(wanted)
    end
    local goal = if pad then stickOf(wanted) else Vector2.zero
    if goal ~= heldStick then
        if goal.Magnitude > 0 then
            if sendStick(goal) then
                heldStick = goal
                repeatAt = os.clock() + REPEAT_GAP
                if not echoed and echoUntil == nil then
                    echoUntil = os.clock() + ECHO_WAIT
                end
            else
                heldStick = Vector2.zero
                stickDead = true
            end
        else
            if lastOurs then
                sendStick(Vector2.zero)
            end
            heldStick = Vector2.zero
        end
    end
    for name in KEYS do
        local want = not pad and wanted[name] == true
        if (pressed[name] == true) ~= want then
            if want then
                if send(name, true) then
                    pressed[name] = true
                else
                    pressed[name] = nil
                end
            else
                pressed[name] = nil
                send(name, false)
            end
        end
    end
    local stickOn = heldStick.Magnitude > 0
    Court.Held = pressed.W == true or (stickOn and heldStick.Y > 0.5)
    local any = next(pressed) ~= nil or stickOn
    if Court.Keys and not any then
        Court.KeysOff = os.clock()
    end
    Court.Keys = any
end

local function applyKey()
    applyKeys()
end

function Court.hold(owner: string, down: boolean)
    if not down and not holders[owner] then
        return
    end
    if down then
        local forward: { [string]: boolean } = { W = true }
        holders[owner] = forward
    else
        holders[owner] = nil
    end
    applyKeys()
end

function Court.canPress(): boolean
    return not keyDead and channel() ~= 0 and Court.Focused and (userInput.KeyboardEnabled ~= false or padChannel())
end

function Court.keysIgnored()
    keyDead = true
    applyKeys()
end

function Court.holdKeys(owner: string, set: { [string]: boolean }?)
    if not set and not holders[owner] then
        return
    end
    if set then
        holders[owner] = set
    else
        holders[owner] = nil
    end
    applyKeys()
end

local KEYBOARD_INPUTS: { [string]: boolean } = {
    Keyboard = true, MouseMovement = true, MouseButton1 = true, MouseButton2 = true, MouseButton3 = true, MouseWheel = true,
}

function Court.typing(): boolean
    local ok, kind = pcall(userInput.GetLastInputType, userInput)
    return ok and kind ~= nil and KEYBOARD_INPUTS[kind.Name] == true
end

function Court.steering(mine: any): boolean
    if Court.UserMoving then
        return true
    end
    if Court.TouchOnly and Court.thumb() then
        return true
    end
    if not Court.Keys and os.clock() - Court.KeysOff > 0.3 then
        local humanoid = Court.humanoid(mine)
        if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
            return true
        end
    end
    return Court.userKeys()
end

function Court.userKeys(): boolean
    if userInput:GetFocusedTextBox() then
        return false
    end
    for _, key in MOVE_KEYS do
        local own = (pressed.W and (key == Enum.KeyCode.W)) or (pressed.A and key == Enum.KeyCode.A) or (pressed.S and key == Enum.KeyCode.S) or (pressed.D and key == Enum.KeyCode.D)
        if not own and userInput:IsKeyDown(key) then
            return true
        end
    end
    return Court.Pad and userStick.Magnitude > PAD_DEAD
end

local function padTick(now: number)
    if echoUntil and not echoed and now >= echoUntil then
        echoUntil = nil
        stickDead = true
        applyKeys()
        return
    end
    if heldStick.Magnitude > 0 then
        if not padChannel() or menuPad() then
            applyKeys()
        elseif drifted or (repeatAt and now >= repeatAt) then
            repeatAt = nil
            sendStick(heldStick * (if sentStick == heldStick then 0.998 else 1))
        end
    end
end

local function padInput(object: any, began: boolean)
    local kind = object.UserInputType
    if padTypes[kind] then
        local code = object.KeyCode
        if code == Enum.KeyCode.Thumbstick1 then
            local position = object.Position
            local stick = Vector2.new(position.X, position.Y)
            if ours(stick) then
                echoUntil = nil
                if kind == padDevice then
                    echoed = true
                    lastOurs = true
                else
                    stickDead = true
                    task.defer(applyKeys)
                end
                return
            end
            userStick = stick
            lastOurs = false
            if heldStick.Magnitude > 0 and stick.Magnitude <= PAD_DEAD then
                drifted = true
            end
            if stick.Magnitude >= PAD_ENGAGE then
                Court.Pad = true
                padDevice = kind
            end
        elseif code == Enum.KeyCode.Thumbstick2 then
            local position = object.Position
            if Vector2.new(position.X, position.Y).Magnitude >= PAD_ENGAGE then
                Court.Pad = true
                padDevice = kind
            end
        elseif began then
            Court.Pad = true
            padDevice = kind
        end
        return
    end
    if not began then
        return
    end
    if kind == Enum.UserInputType.Keyboard then
        local own = OWN_KEYS[object.KeyCode] == true and os.clock() - keySentAt < 0.3
        if faking == 0 and not own then
            Court.Pad = false
        end
    elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
        Court.Pad = false
    end
end
local proxyPart: any = nil
local proxyMover: any = nil

function Court.proxy(): (any?, any?)
    local part = proxyPart
    if not part or part.Parent ~= workspace then
        part = workspace:FindFirstChild("ProxyCharacter")
        proxyPart = part
        proxyMover = nil
    end
    if not part or not part:IsA("BasePart") then
        return nil, nil
    end
    local mover = proxyMover
    if not mover or mover.Parent ~= part then
        mover = part:FindFirstChild("MovementVelocity")
        proxyMover = if mover and mover:IsA("BodyVelocity") then mover else nil
        mover = proxyMover
    end
    return part, mover
end

function Court.heading(): Vector3?
    if userInput:GetFocusedTextBox() then
        return nil
    end
    local camera = workspace.CurrentCamera
    if not camera then
        return nil
    end
    local x, z = 0, 0
    if userInput:IsKeyDown(Enum.KeyCode.W) or userInput:IsKeyDown(Enum.KeyCode.Up) then
        z += 1
    end
    if userInput:IsKeyDown(Enum.KeyCode.S) or userInput:IsKeyDown(Enum.KeyCode.Down) then
        z -= 1
    end
    if userInput:IsKeyDown(Enum.KeyCode.D) then
        x += 1
    end
    if userInput:IsKeyDown(Enum.KeyCode.A) then
        x -= 1
    end
    if x == 0 and z == 0 and Court.Pad then
        local stick = if lastOurs and sentStick then sentStick else userStick
        if stick.Magnitude > PAD_DEAD then
            x, z = stick.X, stick.Y
        end
    end
    if x == 0 and z == 0 then
        if userInput.TouchEnabled and Court.UserMoving then
            local part = Court.proxy()
            local velocity = if part then flat(part.AssemblyLinearVelocity) else Vector3.zero
            if velocity.Magnitude > 1 then
                return velocity.Unit
            end
        end
        return nil
    end
    local frame = camera.CFrame
    local forward = flat(frame.LookVector)
    if forward.Magnitude < 0.01 then
        forward = flat(frame.UpVector)
    end
    if forward.Magnitude < 0.01 then
        return nil
    end
    forward = forward.Unit
    local right = Vector3.new(-forward.Z, 0, forward.X)
    return (forward * z + right * x).Unit
end

function Court.sprintHeld(): boolean
    local hook = Env.get(HOOK)
    local calls = if type(hook) == "table" then hook.Calls else nil
    local last = if type(calls) == "table" then calls.Sprint else nil
    if type(last) == "table" and last[1] == true then
        return true
    end
    return userInput:GetFocusedTextBox() == nil and userInput:IsKeyDown(Enum.KeyCode.LeftShift)
end

local rimCache: { any } = {}
local fronts: { [any]: any } = {}
local hoopsFolder: any = nil
local nextRimScan = 0
local rimWait = 0.5
local scopedRims: { any } = {}
local scopeKey: number? = nil
local scopeFirst: any = nil
local myCourt: any = nil
local courtsFolder: any = nil
local nextCourtScan = 0
local courtBoxes: { [any]: any } = {}

local function clearRims()
    table.clear(rimCache)
    table.clear(fronts)
    table.clear(scopedRims)
    scopeKey = nil
    hoopsFolder = nil
end

local function courtModels(): any?
    local folder = courtsFolder
    if folder and folder.Parent then
        return folder
    end
    courtsFolder = nil
    local now = os.clock()
    if now < nextCourtScan then
        return nil
    end
    nextCourtScan = now + 3
    local map = workspace:FindFirstChild("Map")
    folder = if map then map:FindFirstChild("Courts") else nil
    courtsFolder = folder
    return folder
end

local boundSets: { any } = {}
local nextBoundScan = 0

local function scanBounds()
    table.clear(boundSets)
    local folder = courtModels()
    if not folder then
        return
    end
    for _, holder in folder:GetDescendants() do
        if holder.Name ~= "OutOfBounds" then
            continue
        end
        local parts: { any } = {}
        local low: Vector3? = nil
        local high: Vector3? = nil
        for _, part in holder:GetChildren() do
            if not part:IsA("BasePart") then
                continue
            end
            local frame, half = part.CFrame, part.Size / 2
            local reach = frame.RightVector:Abs() * half.X + frame.UpVector:Abs() * half.Y + frame.LookVector:Abs() * half.Z
            local least, most = part.Position - reach, part.Position + reach
            low = if low then low:Min(least) else least
            high = if high then high:Max(most) else most
            table.insert(parts, part)
        end
        if low and high then
            table.insert(boundSets, { Center = (low + high) / 2, Parts = parts })
        end
    end
end

local function boundsAt(position: Vector3): { any }
    local now = os.clock()
    if now >= nextBoundScan then
        nextBoundScan = now + 5
        scanBounds()
    end
    local parts: { any } = {}
    local best = math.huge
    for _, set in boundSets do
        local offset: Vector3 = set.Center - position
        local distance = offset.X * offset.X + offset.Z * offset.Z
        if distance < best then
            best = distance
            parts = set.Parts
        end
    end
    return parts
end

function Court.leavesCourt(from: Vector3, to: Vector3, margin: number): boolean
    for _, part in boundsAt(from) do
        local half = part.Size / 2
        for _, point in { (from + to) / 2, to } do
            local offset = part.CFrame:PointToObjectSpace(point)
            if math.abs(offset.X) <= half.X + margin and math.abs(offset.Z) <= half.Z + margin then
                return true
            end
        end
    end
    return false
end

local BACK_SIDE: { [string]: number } = { StepBack = 0, SnatchBack = 3 }
local BACK_REACH = 6
local EDGE_MARGIN = 1.2

function Court.backsOut(root: any, move: string, hand: string): boolean
    local side = BACK_SIDE[move]
    if not side then
        return false
    end
    local look: Vector3 = Court.flat(root.CFrame.LookVector)
    if look.Magnitude < 0.01 then
        return false
    end
    look = look.Unit
    local right = Vector3.new(-look.Z, 0, look.X)
    local from: Vector3 = root.Position
    local to = from - look * BACK_REACH + right * (if hand == "R" then -side else side)
    return Court.leavesCourt(from, to, EDGE_MARGIN)
end

local function boxOf(court: any): any?
    local box = courtBoxes[court]
    if box == nil then
        local ok, frame, size = pcall(court.GetBoundingBox, court)
        box = if ok then { frame, size } else false
        courtBoxes[court] = box
    end
    return box or nil
end

local function inside(box: any, position: Vector3, margin: number): boolean
    local offset = box[1]:PointToObjectSpace(position)
    local half = box[2] / 2
    return math.abs(offset.X) <= half.X + margin and math.abs(offset.Z) <= half.Z + margin
end

local function scope(mine: any)
    local number = if mine then mine:GetAttribute("CourtNumber") else nil
    local key = if type(number) == "number" and number > 0 then number * 1000 + #rimCache else nil
    if key == scopeKey and scopeFirst == rimCache[1] then
        return
    end
    table.clear(scopedRims)
    myCourt = nil
    scopeKey = nil
    scopeFirst = rimCache[1]
    if not key then
        return
    end
    local folder = courtModels()
    if not folder then
        return
    end
    scopeKey = key
    for _, court in folder:GetChildren() do
        if court:GetAttribute("CourtNumber") == number then
            myCourt = court
            break
        end
    end
    local hoops = if myCourt then myCourt:GetAttribute("Hoops") else nil
    if type(hoops) ~= "string" or not hoopsFolder then
        return
    end
    local names: { [string]: boolean } = {}
    for name in string.gmatch(hoops, "[^,;%s]+") do
        names[name] = true
    end
    local box = boxOf(myCourt)
    for _, rim in rimCache do
        local model = rim
        while model.Parent and model.Parent ~= hoopsFolder do
            model = model.Parent
        end
        if (model.Parent == hoopsFolder and names[model.Name]) or (box and inside(box, rim.Position, 4)) then
            table.insert(scopedRims, rim)
        end
    end
end

local function foreign(position: Vector3): boolean
    local folder = courtsFolder
    if not myCourt or not folder or not folder.Parent then
        return false
    end
    local own = boxOf(myCourt)
    if not own or inside(own, position, 6) then
        return false
    end
    for _, court in folder:GetChildren() do
        if court ~= myCourt and court:GetAttribute("CourtNumber") ~= nil then
            local box = boxOf(court)
            if box and inside(box, position, 0) then
                return true
            end
        end
    end
    return false
end

function Court.rims(): { any }
    if scopedRims[1] then
        return scopedRims
    end
    if rimCache[1] then
        return rimCache
    end
    local now = os.clock()
    if now < nextRimScan then
        return rimCache
    end
    local hoops = workspace:FindFirstChild("Hoops", true)
    if hoops then
        hoopsFolder = hoops
        for _, descendant in hoops:GetDescendants() do
            if descendant.Name == "Rim" and descendant:IsA("BasePart") then
                table.insert(rimCache, descendant)
            end
        end
    end
    rimWait = if rimCache[1] then 0.5 else math.min(rimWait * 1.5, 4)
    nextRimScan = now + rimWait
    return rimCache
end

function Court.rimDistance(position: Vector3): (number?, any?)
    local best: number? = nil
    local bestRim: any? = nil
    for _, rim in Court.rims() do
        local offset = rim.Position - position
        local distance = math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
        if not best or distance < best then
            best = distance
            bestRim = rim
        end
    end
    return best, bestRim
end

function Court.facingRim(root: any, facing: number, range: number): (any?, number)
    local look = flat(root.CFrame.LookVector)
    local origin = root.Position
    local best: any? = nil
    local bestDistance = math.huge
    for _, rim in Court.rims() do
        local toRim = flat(rim.Position - origin)
        local away = toRim.Magnitude
        local dot = if away > 0.01 then look:Dot(toRim) / away else 1
        if dot >= facing and away <= range and away < bestDistance then
            best = rim
            bestDistance = away
        end
    end
    return best, bestDistance
end

local function boardFront(rim: any): (Vector3?, Vector3?)
    local hoops = hoopsFolder
    if not hoops then
        return nil, nil
    end
    local model = rim
    while model.Parent and model.Parent ~= hoops do
        model = model.Parent
    end
    if model == rim or model.Parent ~= hoops then
        return nil, nil
    end
    local origin = rim.Position
    local board: any = nil
    local sum = Vector3.zero
    local weight = 0
    for _, descendant in model:GetDescendants() do
        if descendant ~= rim and descendant:IsA("BasePart") then
            local offset = flat(descendant.Position - origin)
            if offset.Magnitude > 14 then
                return nil, nil
            end
            local name = string.lower(descendant.Name)
            if not board and (string.find(name, "board", 1, true) or string.find(name, "glass", 1, true)) then
                board = descendant
            end
            if name ~= "rim" and not string.find(name, "net", 1, true) then
                local size = descendant.Size
                local volume = size.X * size.Y * size.Z
                sum += offset * volume
                weight += volume
            end
        end
    end
    local named: Vector3? = nil
    if board then
        local away = flat(origin - board.Position)
        if away.Magnitude > 0.3 then
            named = away.Unit
        end
    end
    local massed: Vector3? = nil
    if weight > 0 then
        local away = sum / -weight
        if away.Magnitude > 0.3 then
            massed = away.Unit
        end
    end
    return named, massed
end

local function oppositeFront(rim: any): (Vector3?, boolean)
    local origin = rim.Position
    local first: any = nil
    local best: any = nil
    local bestDistance = math.huge
    local single = true
    for _, other in rimCache do
        if other ~= rim then
            local distance = flat(other.Position - origin).Magnitude
            if distance >= FAR_RIM then
                if not first then
                    first = other
                elseif (other.Position - first.Position).Magnitude > 25 then
                    single = false
                end
                if distance < bestDistance then
                    best = other
                    bestDistance = distance
                end
            end
        end
    end
    if not best then
        return nil, false
    end
    return flat(best.Position - origin).Unit, single
end

function Court.front(rim: any): Vector3?
    local known = fronts[rim]
    if known ~= nil then
        return if known then known else nil
    end
    local found: Vector3? = nil
    local ok, named, massed = pcall(boardFront, rim)
    local across, single = oppositeFront(rim)
    if ok and named then
        found = named
    elseif across and single then
        found = across
    elseif ok and massed then
        found = massed
    else
        found = across
    end
    fronts[rim] = found or false
    return found
end

function Court.frontOf(rim: any, position: Vector3): (number?, number)
    local front = Court.front(rim)
    if not front then
        return nil, 0
    end
    local offset = flat(position - rim.Position)
    local ahead = offset:Dot(front)
    return ahead, (offset - front * ahead).Magnitude
end

function Court.goal(character: any): any?
    local entry = record(character)
    local value = entry.Goal
    if not value or not value:IsDescendantOf(character) then
        local folder = character:FindFirstChild("Attributes")
        value = if folder then folder:FindFirstChild("Goal") else nil
        entry.Goal = value
    end
    if not value or not value:IsA("ObjectValue") then
        return nil
    end
    local target = value.Value
    local position: Vector3? = nil
    if target and target:IsA("BasePart") then
        position = target.Position
    elseif target and target:IsA("Model") then
        position = target:GetPivot().Position
    end
    if not position then
        return nil
    end
    local distance, rim = Court.rimDistance(position)
    return if distance and distance < 20 then rim else nil
end

function Court.nearestFoe(position: Vector3): number
    local best = math.huge
    local roots = Court.Roots
    local foe = Court.Foe
    for index = 1, Court.Count do
        if foe[index] then
            local distance = (roots[index].Position - position).Magnitude
            if distance < best then
                best = distance
            end
        end
    end
    return best
end

local ballFolder: any = nil
local ballPart: any = nil
local nextBall = 0

function Court.ball(): any?
    local now = Court.Now
    local ball = ballPart
    if ball and now < nextBall and ballFolder and ball:IsDescendantOf(ballFolder) then
        return ball
    end
    nextBall = now + 0.25
    ballPart = nil
    local folder = ballFolder
    if not folder or folder.Parent ~= workspace then
        folder = workspace:FindFirstChild("Basketballs")
        ballFolder = folder
    end
    if not folder then
        return nil
    end
    local origin = if Court.Root then Court.Root.Position else nil
    local bestDistance = math.huge
    for _, child in folder:GetChildren() do
        local part: any = nil
        if child:IsA("BasePart") then
            part = child
        elseif child:IsA("Model") then
            part = child.PrimaryPart
        end
        if part and not foreign(part.Position) then
            local distance = if origin then (part.Position - origin).Magnitude else 0
            if distance < bestDistance then
                bestDistance = distance
                ballPart = part
            end
        end
    end
    return ballPart
end

function Court.ballNear(position: Vector3, reach: number): boolean?
    Court.ball()
    local folder = ballFolder
    if not folder then
        return nil
    end
    local any = false
    for _, child in folder:GetChildren() do
        local part: any = nil
        if child:IsA("BasePart") then
            part = child
        elseif child:IsA("Model") then
            part = child.PrimaryPart
        end
        if part then
            any = true
            if (part.Position - position).Magnitude <= reach then
                return true
            end
        end
    end
    return if any then false else nil
end

local lastBall: Vector3? = nil

local function trackDead(inbound: boolean)
    if inbound then
        Court.Dead = true
    elseif Court.TeamBall or Court.FoeBall then
        Court.Dead = false
        lastBall = nil
        return
    end
    local ball = Court.ball()
    if not ball then
        lastBall = nil
        return
    end
    local where: Vector3 = ball.Position
    local before = lastBall
    lastBall = where
    if not before or where.Y >= before.Y then
        return
    end
    for _, rim in Court.rims() do
        local center: Vector3 = rim.Position
        local dx, dz = where.X - center.X, where.Z - center.Z
        if dx * dx + dz * dz < 1.44 and before.Y >= center.Y - 0.3 and where.Y < center.Y - 0.3 then
            Court.Dead = true
        end
    end
end

local WHISTLES = { "FOUL", "OUT OF BOUNDS", "VIOLATION", "SCORED", "INBOUND", "TRAVEL", "GOALTEND", "TIMEOUT", "HALFTIME", "END OF" }
local WHISTLE_WAIT = 6
local WHISTLE_MAX = 15

local statusLabel: any = nil
local statusText = ""
local whistleOn = false
local whistleSeen = false
local whistleAt = -math.huge

local function banner(player: any): any?
    if statusLabel and statusLabel:IsDescendantOf(player) then
        return statusLabel
    end
    statusLabel = nil
    local gui = player:FindFirstChild("PlayerGui")
    local screen = if gui then gui:FindFirstChild("UI") else nil
    local main = if screen then screen:FindFirstChild("MainFrame") else nil
    local label = if main then main:FindFirstChild("Status") else nil
    if label and label:IsA("TextLabel") then
        statusLabel = label
        statusText = label.Text
    end
    return statusLabel
end

local function whistled(player: any, inbound: boolean, now: number): boolean
    local label = if player then banner(player) else nil
    if label and label.Text ~= statusText then
        statusText = label.Text
        local upper = string.upper(statusText)
        for _, word in WHISTLES do
            if string.find(upper, word, 1, true) then
                whistleOn, whistleSeen, whistleAt = true, false, now
                break
            end
        end
    end
    if whistleOn then
        if inbound then
            whistleSeen = true
        elseif whistleSeen then
            whistleOn = false
        end
        if now - whistleAt > (if whistleSeen then WHISTLE_MAX else WHISTLE_WAIT) then
            whistleOn = false
        end
    end
    return whistleOn
end

local function trim(list: { any }, from: number, to: number)
    for index = from, to do
        list[index] = nil
    end
end

local function sameCourt(mine: any, character: any): boolean
    local court = mine:GetAttribute("CourtNumber")
    local theirs = character:GetAttribute("CourtNumber")
    if type(court) == "number" and court > 0 and type(theirs) == "number" and theirs > 0 and theirs ~= court then
        return false
    end
    local bot = Court.bot(character)
    local together = mine:GetAttribute("InGame") == true and character:GetAttribute("InGame") == true
    if (type(court) ~= "number" or court == 0) and type(theirs) == "number" and theirs > 0 and not bot and not together then
        return false
    end
    if bot or character:GetAttribute("TeamIndex") ~= 0 then
        return true
    end
    if mine:GetAttribute("OnCourt") == true and character:GetAttribute("OnCourt") == false then
        return false
    end
    if mine:GetAttribute("InGame") == true and character:GetAttribute("InGame") == false then
        return false
    end
    return true
end

function Court.refresh(now: number)
    Court.Now = now
    padTick(now)
    updatePing(now)
    settleTrials(now)
    local first = rimCache[1]
    if first and not first:IsDescendantOf(workspace) then
        clearRims()
    end
    local folder = characters(now)
    local player = players.LocalPlayer
    local mine = if folder and player then folder:FindFirstChild(player.Name) else nil
    local root = if mine then Court.root(mine) else nil
    Court.Mine = mine
    Court.Root = root
    scope(mine)
    Court.Action = if mine then mine:GetAttribute("Action") else nil
    Court.HasBall = mine ~= nil and Court.holds(mine)
    local forced = Court.forced(mine)
    if mine and (Court.walking(mine) or Court.stunned(mine)) then
        Court.FreeAt = now
    end
    if mine and Court.walking(mine) then
        Court.WalkAt = now
    end
    local hands = mine ~= nil and (forced or now - (Court.FreeAt or -math.huge) < GRACE)
    if forced ~= Court.Forced or hands ~= Court.HandsOff then
        Court.Forced = forced
        Court.HandsOff = hands
        applyKeys()
    end
    local chars, roots, foe, carry, held = Court.Chars, Court.Roots, Court.Foe, Court.Carry, Court.Ball
    local count = 0
    local teamBall = Court.HasBall
    local foeBall = false
    local foul = Court.Action == "Fouled"
    local inbound = Court.Action == "Inbounding"
    local walkers = if Court.Action == "Moving" then 1 else 0
    local throws = false
    local live = false
    if mine then
        if mine:GetAttribute("FreeThrow") == true or mine:GetAttribute("WatchingFreeThrow") == true then
            throws = true
        end
    end
    if folder and mine then
        for _, character in roster do
            if character.Parent == folder and Court.valid(character, mine) and sameCourt(mine, character) then
                local other = Court.root(character)
                if other then
                    count += 1
                    local theirAction = character:GetAttribute("Action")
                    if theirAction == "Inbounding" or character:GetAttribute("Inbounding") == true then
                        inbound = true
                    end
                    if theirAction == "Fouled" then
                        foul = true
                    end
                    if theirAction == "Moving" then
                        walkers += 1
                    end
                    local shooter = character:GetAttribute("FreeThrow") == true
                    if (shooter or character:GetAttribute("WatchingFreeThrow") == true) and character:GetAttribute("InGame") ~= false then
                        throws = true
                    end
                    if not shooter and type(theirAction) == "string" and LIVE_ACTIONS[theirAction] then
                        live = true
                    end
                    local enemy = Court.enemy(mine, character)
                    local has = Court.holds(character)
                    chars[count] = character
                    roots[count] = other
                    Court.Motion[count] = track(character, other, now)
                    foe[count] = enemy
                    carry[count] = has
                    held[count] = has and Court.carries(character, other)
                    if has then
                        if enemy then
                            foeBall = true
                        else
                            teamBall = true
                        end
                    end
                end
            end
        end
    end
    local before = Court.Count
    if before > count then
        trim(chars, count + 1, before)
        trim(roots, count + 1, before)
        trim(foe, count + 1, before)
        trim(carry, count + 1, before)
        trim(held, count + 1, before)
        trim(Court.Motion, count + 1, before)
    end
    Court.Count = count
    Court.TeamBall = teamBall
    Court.FoeBall = foeBall
    Court.Foul = foul
    local foeHeld = false
    for index = 1, count do
        if foe[index] and held[index] then
            foeHeld = true
            break
        end
    end
    Court.FoeHeld = foeHeld
    trackDead(inbound)
    local frozenEvent = player ~= nil and (player:GetAttribute("LiveEventFrozen") == true or player:GetAttribute("WatchingReplay") == true)
    local called = whistled(player, inbound, now)
    local stopped = called or foul or walkers >= 2 or (throws and not live) or frozenEvent or workspace:GetAttribute("FreecamEnabled") == true
    if stopped then
        Court.StoppedAt = now
    end
    Court.Stopped = stopped
end

local links: { any } = {}
local touches: { [any]: Vector3 } = {}
Court.TouchOnly = false

function Court.thumb(): boolean
    if next(touches) == nil then
        return false
    end
    local camera = workspace.CurrentCamera
    local width = if camera then camera.ViewportSize.X else 0
    for input, start in touches do
        if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
            touches[input] = nil
        else
            local now = input.Position
            local dx, dy = now.X - start.X, now.Y - start.Y
            if (width <= 0 or start.X < width * 0.5) and dx * dx + dy * dy > 100 then
                return true
            end
        end
    end
    return false
end

function Court.start()
    pcall(function()
        Court.TouchOnly = userInput.TouchEnabled == true and userInput.KeyboardEnabled ~= true
        table.insert(links, userInput.TouchStarted:Connect(function(input: any)
            touches[input] = input.Position
        end))
        table.insert(links, userInput.TouchEnded:Connect(function(input: any)
            touches[input] = nil
        end))
    end)
    pcall(function()
        table.insert(links, userInput.InputBegan:Connect(function(input: any)
            padInput(input, true)
        end))
        table.insert(links, userInput.InputChanged:Connect(function(input: any)
            padInput(input, false)
        end))
        table.insert(links, userInput.InputEnded:Connect(function(input: any)
            if padTypes[input.UserInputType] and input.KeyCode == Enum.KeyCode.Thumbstick1 then
                padInput(input, false)
            end
        end))
        local last = userInput:GetLastInputType()
        if padTypes[last] then
            Court.Pad = true
            padDevice = last
        end
    end)
    local ok = pcall(function()
        table.insert(links, userInput.WindowFocusReleased:Connect(function()
            Court.Focused = false
            applyKey()
        end))
        table.insert(links, userInput.WindowFocused:Connect(function()
            Court.Focused = true
        end))
    end)
    if not ok then
        Court.Focused = true
    end
end

function Court.stop()
    table.clear(holders)
    applyKey()
    for _, link in links do
        pcall(link.Disconnect, link)
    end
    table.clear(links)
    table.clear(touches)
    unbindRoster()
    table.clear(trials)
end

return Court
end
modules["defense"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Config: typeof(require("./config")) = import("config")
local Drive: typeof(require("./drive")) = import("drive")

local players: any = game:GetService("Players")

local Defense = {}
Defense.__index = Defense

type Map = { [string]: any }

local STEAL_COOLDOWN_MIN = 1.0
local STEAL_COOLDOWN_MAX = 1.4
local REACT_MIN = 0.12
local REACT_MAX = 0.25
local STILL_SPEED = 2
local STILL_TIME = 0.35
local STILL_DRIFT = 0.35
local BALL_REACH = 6
local BOT_BUSY: { [string]: boolean } = { Shooting = true, Dunking = true, Layup = true, ContactLayup = true, Gathering = true, Passing = true, AwaitingPass = true, CatchingPass = true, MovingShot = true }
local TRAIL = 64
local STAND_IN = 0.8
local STAND_OUT = 1.2
local STAND_SPEED = 2.5
local STAND_LEAVE = 2
local STAND_DRIVE = 2.5
local SPRINT_EXTRA = 3.35
local SLOW_DOWN = 40
local BLEND_NEAR = 4
local BLEND_SPAN = 8
local BLEND_CLOSING = 0.35
local LEAD_MOST = 5
local INTERCEPT_MOST = 3
local CUT_ON = 9
local CUT_OFF = 5
local CUT_START = 0.3
local CUT_DONE = 0.8
local CUT_RIM = 2.5
local CUT_STEP = 1.5
local ROOM_BIAS = 0.8
local LATERAL_SHARE = 0.65
local ALONG_LEAD = 0.35
local G_KEEP = 0.8
local LANE_FROM = 8
local LANE_SPAN = 10
local LANE_MOST = 0.4
local JIGGLE = 2
local JIGGLE_SPAN = 4
local FAST_ON = 14
local FAST_OFF = 11
local PACE_MIN = 0.6
local PACE_MAX = 1.4
local KEY_ON = 1.6
local KEY_OFF = 0.8
local GAP_WIDTH = 0.2
local WANDER_RATE = 1.3
local CHOP = 5
local EXTRA = 3.5
local SQUARE = 0.2
local SQUARED = 0.75
local SHADE = 0.9
local RECOVER = 5
local RECOVERED = 3.5
local SECTOR = math.pi / 4
local KEYSETS: { [number]: { [string]: boolean } } = {
    [0] = { W = true },
    [1] = { W = true, D = true },
    [2] = { D = true },
    [3] = { S = true, D = true },
    [4] = { S = true },
    [5] = { S = true, A = true },
    [6] = { A = true },
    [7] = { W = true, A = true },
}
local HOLD_ANGLE = math.rad(34)
local USER_GRACE = 0
local FACING = 0.35
local FOLLOW_SLACK = 1.1
local HOLD_GAP = 0.3
local DROP_GAP = 0.5
local DROP_TRIES = 6
local OWN_KEEP = 1.5
local RESEND_MIN = 0.35
local REFRESH = 5
local STALL_LIMIT = 1.2
local RECOVER_LIMIT = 3.5
local PICKUP_MIN = 0.15
local PICKUP_MAX = 0.3

local FACE_SHARE = 0.45
local FACE_RIM_NEAR = 10
local SWAY_RATE = 0.9

local LEGIT: { [string]: any } = {
    Lag = 0.07,
    Window = 0.1,
    ReadRate = 18,
    Arrive = 4,
    SpotRate = 14,
    Wander = 0.25,
    Sway = 0.3,
    Plant = 0.07,
    PaceLow = 0.93,
    Ramp = 0.18,
    RampFloor = 0.6,
    Drive = { Accel = 130, Turn = math.rad(400) },
    Chase = { Accel = 130, Turn = math.rad(400), Free = true },
    GapBase = 3.8,
    GapSpeed = 2.4,
    Horizon = 0.3,
    TopBonus = 1.5,
    Catch = 1.5,
    CatchMost = 6,
    Near = 3,
    KeyChange = 0.15,
    KeyBack = 0.24,
    WantRate = 22,
    Ease = 0.35,
    Anticipate = 0.3,
    Start = 1,
    Switch = 0.5,
    Pickup = 1.1,
}

local HOLD_ON = { HoldingG = true }
local HOLD_OFF = { HoldingG = false }
local NO_FOLLOW: { [string]: boolean } = { Shooting = true, Dunking = true, Layup = true, Gathering = true, Stealing = true, Blocking = true, Jumping = true, Rebounding = true, Passing = true, Inbounding = true, Stunned = true, Fouled = true, Diving = true }
local SHOOTING: { [string]: boolean } = { Shooting = true, Dunking = true }

local flat = Court.flat
local random = Random.new()

local STEAL_FORMS: { (any) -> ...any } = {
    function(_: any): ...any
        return
    end,
    function(_: any): ...any
        return { Steal = true }
    end,
    function(_: any): ...any
        return { Stealing = true }
    end,
}

local function stealing(mine: any): boolean
    return mine.Parent ~= nil and mine:GetAttribute("Action") == "Stealing"
end

function Defense.new(read: (string) -> any, player: any?): any
    return setmetatable({
        Read = read,
        Player = player,
        P = LEGIT,
        Recovering = false,
        LastSteal = -math.huge,
        StealWait = STEAL_COOLDOWN_MIN,
        InRange = nil :: any,
        InRangeAt = 0,
        React = REACT_MIN,
        Trail = table.create(TRAIL, Vector3.zero) :: { Vector3 },
        TrailAt = table.create(TRAIL, -math.huge) :: { number },
        TrailIndex = 0,
        Guarding = false,
        Owned = nil :: any,
        Drops = 0,
        GuardOn = nil :: any,
        GuardAt = 0,
        HoldAt = -math.huge,
        Handler = nil :: any,
        Target = nil :: any,
        Following = false,
        Spot = nil :: Vector3?,
        SpotFor = nil :: any,
        SeenFor = nil :: any,
        SeenAt = Vector3.zero,
        Velocity = Vector3.zero,
        FoeRim = nil :: any,
        FoeAt = -math.huge,
        TeamRim = nil :: any,
        TeamAt = -math.huge,
        Guess = nil :: any,
        EngageFor = nil :: any,
        EngageAt = 0,
        Gap = 0,
        Checked = {} :: { [any]: boolean },
        GoalScore = 0,
        Standing = false,
        Pace = 1,
        LastMine = nil :: any,
        Errors = 0,
        LastError = nil :: string?,
        StallAt = nil :: number?,
        RecoverAt = 0,
        Stats = { Steers = 0, Heals = 0, Presses = 0, Resyncs = 0 } :: { [string]: number },
    }, Defense)
end

local function nearest(origin: Vector3, range: number, holderOnly: boolean, current: any): any?
    local best: any? = nil
    local bestDistance = range
    local chars, roots, foe, held = Court.Chars, Court.Roots, Court.Foe, Court.Ball
    for index = 1, Court.Count do
        if foe[index] and (not holderOnly or held[index]) then
            local distance = (roots[index].Position - origin).Magnitude
            if chars[index] == current then
                distance -= 2
            end
            if distance <= bestDistance then
                best = chars[index]
                bestDistance = distance
            end
        end
    end
    return best
end

local function pastAt(trail: { Vector3 }, trailAt: { number }, slot: number, when: number): (Vector3, number)
    local newerPos, newerAt = trail[slot], trailAt[slot]
    for back = 1, TRAIL - 1 do
        local index = (slot - back - 1) % TRAIL + 1
        local at = trailAt[index]
        if at == -math.huge then
            break
        end
        if at <= when then
            local span = newerAt - at
            if span > 0.0001 then
                return trail[index]:Lerp(newerPos, (when - at) / span), when
            end
            return trail[index], at
        end
        newerPos, newerAt = trail[index], at
    end
    return newerPos, newerAt
end

function Defense.setGuard(self: any, on: boolean, again: boolean?, urgent: boolean?): boolean
    if self.Guarding == on and not again then
        return false
    end
    local now = os.clock()
    if not urgent and now - self.HoldAt < HOLD_GAP then
        return false
    end
    local remote = Court.input("HoldG")
    if not remote then
        return false
    end
    if not Court.send(remote, if on then HOLD_ON else HOLD_OFF) then
        return false
    end
    self.HoldAt = now
    self.Guarding = on
    if on then
        self.Owned = Court.Mine
        self.Drops = 0
    end
    return true
end

function Defense.dropStance(self: any, mine: any, now: number, force: boolean)
    if mine:GetAttribute("HoldingG") ~= true then
        self.Drops = 0
        if now - self.HoldAt > OWN_KEEP then
            self.Owned = nil
        end
        return
    end
    local owned = self.Owned == mine
    if not owned and not force then
        return
    end
    if self.Drops >= (if owned then DROP_TRIES else 1) or now - self.HoldAt < DROP_GAP then
        return
    end
    if self:setGuard(false, true, true) then
        self.Drops += 1
    end
end

function Defense.rest(self: any)
    self.Recovering = false
    self:settle()
    self.Following = false
    self.Spot = nil
    self.SpotFor = nil
    self.SeenFor = nil
    self.Standing = false
    self.Top = nil
    self.EaseUntil = nil
    self.StallAt = nil
    self.WantLast = nil
    self.Cutting = nil
    self.Front = nil
    self.PlantUntil = nil
end

function Defense.settle(self: any)
    self.Sector = nil
    Court.holdKeys("Guard", nil)
    Drive.clear("Guard")
end

function Defense.reset(self: any)
    self.GuardOn = nil
    self.SeenTarget = nil
    self.PressAt = nil
    self.Target = nil
    self.Handler = nil
    self.EngageFor = nil
    self.FaceWant = false
    self.WantHold = false
    self.InRange = nil
    self:rest()
end

function Defense.recover(self: any, now: number)
    if not self.Recovering then
        self.Recovering = true
        self.RecoverAt = now
    end
    self.GuardOn = nil
end

function Defense.learn(self: any, now: number)
    local checked = self.Checked
    for character in checked do
        if character.Parent == nil or not SHOOTING[character:GetAttribute("Action")] then
            checked[character] = nil
        end
    end
    local chars, roots, foe = Court.Chars, Court.Roots, Court.Foe
    for index = 1, Court.Count do
        if SHOOTING[chars[index]:GetAttribute("Action")] then
            local distance, rim = Court.rimDistance(roots[index].Position)
            if distance and rim and distance < 45 then
                self:check(chars[index], rim)
                if foe[index] then
                    self.FoeRim, self.FoeAt = rim, now
                else
                    self.TeamRim, self.TeamAt = rim, now
                end
            end
        end
    end
    if SHOOTING[Court.Action] and Court.Root then
        local distance, rim = Court.rimDistance(Court.Root.Position)
        if distance and rim and distance < 45 then
            self:check(Court.Mine, rim)
            self.TeamRim, self.TeamAt = rim, now
        end
    end
end

function Defense.check(self: any, character: any, rim: any)
    if self.Checked[character] then
        return
    end
    self.Checked[character] = true
    local goal = Court.goal(character)
    if goal then
        self.GoalScore += if goal == rim then 1 else -2
    end
end

function Defense.goal(self: any, character: any?): any?
    if not character or self.GoalScore < 0 then
        return nil
    end
    return Court.goal(character)
end

local function farthestFrom(rim: any): any?
    local best: any? = nil
    local bestDistance = 30
    for _, other in Court.rims() do
        local distance = (other.Position - rim.Position).Magnitude
        if distance > bestDistance then
            best = other
            bestDistance = distance
        end
    end
    return best
end

function Defense.known(self: any): (any?, any?)
    if self.FoeRim and self.FoeRim.Parent == nil then
        self.FoeRim = nil
    end
    if self.TeamRim and self.TeamRim.Parent == nil then
        self.TeamRim = nil
    end
    return self.FoeRim, self.TeamRim
end

function Defense.attackRim(self: any): any?
    local own = self:goal(Court.Mine)
    if own then
        return own
    end
    local foeRim, teamRim = self:known()
    if teamRim and (not foeRim or self.TeamAt >= self.FoeAt) then
        return teamRim
    end
    if foeRim then
        return farthestFrom(foeRim)
    end
    return nil
end

function Defense.rimFor(self: any, theirs: Vector3, mine: Vector3, target: any?): any?
    local rims = Court.rims()
    local count = #rims
    if count == 0 then
        return nil
    end
    if count == 1 then
        return rims[1]
    end
    local goal = self:goal(target)
    if goal then
        return goal
    end
    local own = self:goal(Court.Mine)
    if own then
        local other = farthestFrom(own)
        if other then
            return other
        end
    end
    local foeRim, teamRim = self:known()
    if foeRim and (not teamRim or self.FoeAt >= self.TeamAt) then
        return foeRim
    end
    if teamRim then
        local other = farthestFrom(teamRim)
        if other then
            return other
        end
    end
    if foeRim then
        return foeRim
    end
    local moving = self.Velocity
    local speed = moving.Magnitude
    local best: any? = nil
    local bestScore = math.huge
    local guessScore: number? = nil
    for _, rim in rims do
        local score = flat(rim.Position - mine).Magnitude - flat(rim.Position - theirs).Magnitude
        if speed > 8 then
            local toward = flat(rim.Position - theirs)
            if toward.Magnitude > 2 then
                score -= math.max(toward.Unit:Dot(moving / speed), 0) * math.min(speed, 20) * 0.6
            end
        end
        if score < bestScore then
            best = rim
            bestScore = score
        end
        if rim == self.Guess then
            guessScore = score
        end
    end
    if guessScore and guessScore - bestScore < 20 then
        return self.Guess
    end
    self.Guess = best
    return best
end

function Defense.frontAxis(self: any, target: any, theirRoot: any, at: Vector3, here: Vector3): (Vector3, boolean, number?, number?)
    local look = flat(theirRoot.CFrame.LookVector)
    local face: Vector3? = if look.Magnitude > 0.1 then look.Unit else nil
    local rim = self:rimFor(at, here, target)
    if rim then
        local toRim = flat(rim.Position - at)
        local length = toRim.Magnitude
        local mineToRim = flat(rim.Position - here).Magnitude
        if length > 1.5 then
            local axis = toRim / length
            if face then
                local share = FACE_SHARE * math.clamp(face:Dot(axis) + 0.3, 0, 1) * math.clamp((length - 4) / FACE_RIM_NEAR, 0, 1)
                if share > 0 then
                    local mixed = axis * (1 - share) + face * share
                    if mixed.Magnitude > 0.1 then
                        axis = mixed.Unit
                    end
                end
            end
            return axis, true, length, mineToRim
        end
    end
    if face then
        return face, false, nil, nil
    end
    local away = flat(here - at)
    if away.Magnitude > 0.5 then
        return away.Unit, false, nil, nil
    end
    return Vector3.new(0, 0, 1), false, nil, nil
end

function Defense.easeOut(self: any, root: any, now: number)
    local p: { [string]: any } = self.P or LEGIT
    local moving = Drive.velocity("Guard")
    if not moving or moving.Magnitude < 0.4 then
        self:rest()
        return
    end
    if not self.EaseUntil then
        self.EaseUntil = now + p.Ease
    elseif now > self.EaseUntil then
        self:rest()
        return
    end
    self.Following = false
    self.Standing = false
    Drive.set("Guard", root.Position, self.Top or 14, false, false, Vector3.zero, p.Drive)
    self:steerKeys(now, Drive.velocity("Guard"), Vector3.zero)
end

function Defense.follow(self: any, mine: any, root: any, target: any?, now: number, dt: number, delay: number, predict: number)
    local read = self.Read
    local p: { [string]: any } = self.P or LEGIT
    local action = Court.Action
    if action == "BlowbyPush" or action == "Bumping" then
        self.AnkleAt = now
    end
    if (type(action) == "string" and NO_FOLLOW[action]) or mine:GetAttribute("CanMove") == false or mine:GetAttribute("Stunned") == true or Court.handsOff(mine) then
        self.EngageFor = nil
        self:rest()
        return
    end
    if read("AntiAnkle") == true and self.AnkleAt and now - self.AnkleAt < 1.5 and target then
        self.AnkleAt = nil
        self:recover(now)
        self.Ramp = 1
        if self.Player then
            self.Player.WantSprint = now + 0.6
        end
    end
    if Court.steering(mine) then
        self.Handed = true
        self.UserAt = now
        self.Stats.Steers += 1
    end
    if now - (self.UserAt or -math.huge) <= USER_GRACE then
        self.EngageFor = nil
        self:rest()
        return
    end
    local theirRoot = if target and self.MoveOn then Court.root(target) else nil
    if not target or not theirRoot or target:GetAttribute("Action") == "Passing" then
        self.EngageFor = nil
        self:easeOut(root, now)
        return
    end
    if self.EngageFor ~= target then
        local recent = self.Following or now - (self.FollowedAt or -math.huge) < 1.5
        self.EngageFor = target
        local handed = self.Handed == true
        self.Handed = false
        recent = recent or handed
        local wait = if handed then 0 else delay * (if recent then p.Switch else p.Start)
        self.EngageAt = now + (if wait > 0 then random:NextNumber(wait * 0.8, wait * 1.4) else 0)
        self.Gap = if p.Wander > 0 then random:NextNumber(-GAP_WIDTH, GAP_WIDTH) else 0
        self.Phase = random:NextNumber(0, math.pi * 2)
        self.LagScale = if p.Wander > 0 then random:NextNumber(0.85, 1.5) else 1
        self.Ramp = if recent or p.Ramp <= 0 then 1 else 0
    end
    local theirs: Vector3 = theirRoot.Position
    local here: Vector3 = root.Position
    local offset = flat(theirs - here)
    local distance = offset.Magnitude
    local trail, trailAt = self.Trail, self.TrailAt
    local fresh = self.SeenFor ~= target
    if fresh then
        for index = 1, TRAIL do
            trailAt[index] = -math.huge
        end
    end
    local slot = self.TrailIndex % TRAIL + 1
    self.TrailIndex = slot
    trail[slot] = theirs
    trailAt[slot] = now
    local lag = p.Lag * (self.LagScale or 1)
    local seen, seenAt = pastAt(trail, trailAt, slot, now - lag)
    local older, olderAt = pastAt(trail, trailAt, slot, now - lag - p.Window)
    if not fresh and dt > 0 and seenAt - olderAt > 0.02 then
        local measured = flat(seen - older) / (seenAt - olderAt)
        self.Velocity = self.Velocity:Lerp(measured, 1 - math.exp(-p.ReadRate * math.min(dt, 0.1)))
    elseif fresh then
        self.Velocity = Vector3.zero
        self.Standing = false
    end
    self.SeenFor = target
    self.SeenAt = seen
    if now < self.EngageAt then
        self:easeOut(root, now)
        return
    end
    local lead: Vector3 = self.Velocity
    local theirSpeed = lead.Magnitude
    local reachAhead = lead * (predict * p.Horizon)
    if reachAhead.Magnitude > LEAD_MOST then
        reachAhead = reachAhead.Unit * LEAD_MOST
    end
    local pred: Vector3 = seen + reachAhead
    local theirAction = target:GetAttribute("Action")
    if read("AntiAnkle") == true and distance < 8 and (theirAction == "Dribbling" or theirAction == "BlowingBy") then
        self.BraceUntil = now + 0.6
    end
    local wanted = p.GapBase + (self.Gap or 0) + math.sin(now * WANDER_RATE + (self.Phase or 0)) * p.Wander
    if self.BraceUntil and now < self.BraceUntil then
        wanted += 1.2
    end
    local axis: Vector3, onRim, theirToRim, mineToRim = self:frontAxis(target, theirRoot, pred, here)
    local toward: Vector3? = if onRim then axis else nil
    if toward and theirSpeed > LANE_FROM then
        local heading = lead / theirSpeed
        if heading:Dot(axis) > 0 then
            local share = math.clamp((theirSpeed - LANE_FROM) / LANE_SPAN, 0, LANE_MOST)
            local mixed = axis * (1 - share) + heading * share
            if mixed.Magnitude > 0.1 then
                axis = mixed.Unit
            end
        end
    end
    wanted += p.GapSpeed * math.clamp(math.max(lead:Dot(axis), 0) / 18, 0, 1)
    local gap = wanted
    if toward and theirToRim then
        gap = math.min(wanted, math.max(theirToRim - 1.5, 1))
    end
    local across = Vector3.new(-axis.Z, 0, axis.X)
    local raw: Vector3 = seen + across * reachAhead:Dot(across) + axis * (reachAhead:Dot(axis) * ALONG_LEAD + gap)
    if mineToRim and theirToRim and distance < 6 and theirToRim + 1.5 < mineToRim and theirSpeed > 6 and not self.Recovering then
        self:recover(now)
    end
    local walk = mine:GetAttribute("WalkSpeed")
    local base = math.clamp(if type(walk) == "number" then walk else 14, 8, 17)
    local attack = lead:Dot(axis)
    local front = flat(here - seen):Dot(axis)
    local cutting = self.Cutting == true
    if not toward or not theirToRim or attack < CUT_OFF or front > gap * CUT_DONE then
        cutting = false
    elseif attack > CUT_ON and front < gap * CUT_START then
        cutting = true
    end
    self.Cutting = cutting
    self.Front = front
    if cutting and theirToRim then
        local reach = math.min(math.max(attack + p.Catch, base + p.TopBonus + SPRINT_EXTRA), base + SPRINT_EXTRA + p.CatchMost)
        local last = math.max(theirToRim - CUT_RIM, gap)
        local pick = seen + axis * last
        local ahead = gap
        while ahead < last do
            local point = seen + axis * ahead
            if flat(point - here).Magnitude / reach <= ahead / attack then
                pick = point
                break
            end
            ahead += CUT_STEP
        end
        raw = pick
    end
    local hand = target:GetAttribute("Hand")
    if not cutting and (hand == "L" or hand == "R") then
        local right = flat(theirRoot.CFrame.RightVector)
        if right.Magnitude > 0.1 then
            raw += right.Unit * (if hand == "R" then SHADE else -SHADE)
        end
    end
    if not cutting and p.Sway > 0 then
        raw += across * (math.sin(now * SWAY_RATE + (self.Phase or 0) * 1.7) * p.Sway)
    end
    local spot: Vector3? = self.Spot
    if not spot or self.SpotFor ~= target or (raw - spot).Magnitude > 12 then
        spot = raw
    else
        spot = spot:Lerp(raw, 1 - math.exp(-p.SpotRate * math.min(dt, 0.1)))
    end
    self.Spot = spot
    self.SpotFor = target
    self.Following = true
    self.FollowedAt = now
    self.EaseUntil = nil
    local toSpot = flat((spot :: Vector3) - here)
    local span = toSpot.Magnitude
    if not self.Recovering and now - (self.EngageAt or 0) > 0.4 and span > RECOVER and theirSpeed > 6 then
        self:recover(now)
    elseif self.Recovering and (span < RECOVERED or now - (self.RecoverAt or now) > RECOVER_LIMIT) then
        self.Recovering = false
    end
    if self.Player and (self.Recovering or cutting or span > RECOVER + 3 or theirSpeed > base + p.TopBonus - 0.5) then
        self.Player.WantSprint = now + 0.3
    end
    local chasing = self.Recovering or cutting or span > RECOVER + 3 or theirSpeed > base + p.TopBonus - 0.5
    if p.PaceLow < 1 then
        if now >= (self.PaceAt or 0) then
            self.PaceAt = now + PACE_MIN + random:NextNumber() * (PACE_MAX - PACE_MIN)
            self.PaceWant = p.PaceLow + random:NextNumber() * (1 - p.PaceLow)
        end
        local aim = if chasing then 1 else (self.PaceWant or 1)
        self.Pace = (self.Pace or 1) + (aim - (self.Pace or 1)) * (1 - math.exp(-(if chasing then 6 else 2) * math.min(dt, 0.1)))
    else
        self.Pace = 1
    end
    local top = base + p.TopBonus
    if p.Sprint or (chasing and mine:GetAttribute("Sprinting") == true) then
        top += SPRINT_EXTRA
    end
    if chasing then
        top = math.max(top, math.min(theirSpeed + p.Catch, base + SPRINT_EXTRA + p.CatchMost))
    end
    top = math.min(top * self.Pace, 26)
    if p.Ramp > 0 then
        local ramp = math.min((self.Ramp or 1) + dt / p.Ramp, 1)
        self.Ramp = ramp
        top *= p.RampFloor + (1 - p.RampFloor) * ramp * ramp * (3 - 2 * ramp)
    end
    local before: number? = self.Top
    if before and top < before then
        top = math.max(top, before - SLOW_DOWN * math.min(dt, 0.1))
    end
    self.Top = top
    local proxyPart = Court.proxy()
    local mySpeed = if proxyPart then flat(proxyPart.AssemblyLinearVelocity).Magnitude else 0
    if self.Standing then
        local driving = attack > STAND_DRIVE
        if span > STAND_OUT or theirSpeed > STAND_LEAVE or driving then
            self.Standing = false
        end
    elseif span < STAND_IN and theirSpeed < STAND_SPEED and mySpeed < 3 then
        self.Standing = true
    end
    local want: Vector3 = Vector3.zero
    if not self.Standing then
        local cap = top
        if span < CHOP then
            cap = math.min(top, math.max(theirSpeed + EXTRA, span * p.Arrive + 1.5))
        end
        local feed = if cutting then Vector3.zero else lead * math.clamp((theirSpeed - JIGGLE) / JIGGLE_SPAN, 0, 1)
        local close = if span > 0.01 then toSpot / span * math.min(span * p.Arrive, cap) else Vector3.zero
        local sum = feed + close
        if sum.Magnitude > cap and front > 0.5 then
            local share = cap * LATERAL_SHARE
            local sideways = math.clamp(sum:Dot(across), -share, share)
            local left = math.sqrt(math.max(cap * cap - sideways * sideways, 0))
            local along = math.clamp(sum:Dot(axis), -left, left)
            sum = across * sideways + axis * along
        elseif sum.Magnitude > cap and feed.Magnitude > 0.01 then
            local low, high = 0, 1
            for _ = 1, 8 do
                local mid = (low + high) / 2
                if (close + feed * mid).Magnitude > cap then
                    high = mid
                else
                    low = mid
                end
            end
            sum = close + feed * low
        end
        want = sum
        local flow = feed
        local coming = if span > 0.01 then math.max(-flow:Dot(toSpot / span), 0) else 0
        local blend = math.clamp((span - BLEND_NEAR - coming * BLEND_CLOSING) / BLEND_SPAN, 0, 1)
        if blend > 0 then
            local speed = top
            local a = flow:Dot(flow) - speed * speed
            local b = 2 * toSpot:Dot(flow)
            local c = toSpot:Dot(toSpot)
            local t = span / math.max(speed, 1)
            if math.abs(a) < 0.001 then
                if b < 0 then
                    t = -c / b
                end
            else
                local disc = b * b - 4 * a * c
                if disc >= 0 then
                    local spread = math.sqrt(disc)
                    local first = (-b - spread) / (2 * a)
                    local second = (-b + spread) / (2 * a)
                    local best = math.huge
                    if first > 0 then
                        best = first
                    end
                    if second > 0 and second < best then
                        best = second
                    end
                    if best < math.huge then
                        t = best
                    end
                end
            end
            local aim = toSpot + flow * math.min(t, INTERCEPT_MOST)
            local length = aim.Magnitude
            if length > 0.01 then
                want = want:Lerp(aim / length * speed, blend)
            end
        end
    end
    local turning = false
    if self.Standing and distance > 0.5 then
        local facing = flat(root.CFrame.LookVector):Dot(offset / distance)
        if self.FaceWant == true or facing < (if self.Squaring then SQUARED else SQUARE) then
            turning = true
        end
    end
    self.Squaring = turning
    if turning then
        want = offset / distance * 2.5
    end
    if distance > 0.05 then
        local out = offset / -distance
        local mine0: Vector3 = Drive.velocity("Guard") or flat(root.AssemblyLinearVelocity)
        local closingNow = math.max((lead - mine0):Dot(out), 0)
        local room = p.Near + closingNow * 0.15
        if distance < room then
            local into = -want:Dot(out)
            if into > 0 then
                want += out * into
            end
            local around = out + axis * ROOM_BIAS
            want += (if around.Magnitude > 0.01 then around.Unit else out) * ((room - distance) * 6)
        end
    end
    if not turning and span > 1.5 then
        local heading = toSpot / span
        local pushX, pushZ = 0, 0
        local chars, roots = Court.Chars, Court.Roots
        for index = 1, Court.Count do
            if chars[index] ~= target or span > 3 then
                local away = flat(roots[index].Position - here)
                local ahead = away:Dot(heading)
                if ahead > 0.5 and ahead < math.min(span, 5) then
                    local side = away - heading * ahead
                    local off = side.Magnitude
                    if off < 3 then
                        local out = if off > 0.2 then side / -off else Vector3.new(-heading.Z, 0, heading.X)
                        local push = (3 - off) / 3 * 1.4
                        pushX += out.X * push
                        pushZ += out.Z * push
                    end
                end
            end
        end
        if pushX ~= 0 or pushZ ~= 0 then
            local size = want.Magnitude
            want = Vector3.new(want.X + pushX * size * 0.5, 0, want.Z + pushZ * size * 0.5)
        end
    end
    local stalled = span > 2.5 and not self.Standing and Drive.velocity("Guard") == nil
    if stalled then
        self.StallAt = self.StallAt or now
        if now - self.StallAt > STALL_LIMIT then
            self.Stats.Heals += 1
            self.EngageFor = nil
            self:rest()
            return
        end
    else
        self.StallAt = nil
    end
    if p.Plant > 0 and not turning and not self.Recovering and not cutting then
        local current = Drive.velocity("Guard")
        if self.PlantUntil and now < self.PlantUntil then
            want = want * 0.15
        elseif current and current.Magnitude > 6 and want.Magnitude > 6 and current.Unit:Dot(want.Unit) < -0.35 and now > (self.PlantDone or 0) then
            self.PlantUntil = now + random:NextNumber(p.Plant * 0.6, p.Plant * 1.3)
            self.PlantDone = self.PlantUntil + 0.3
            want = want * 0.15
        end
    end
    local held: Vector3? = self.WantLast
    if p.WantRate > 0 and held and not turning then
        want = held:Lerp(want, 1 - math.exp(-p.WantRate * math.min(dt, 0.1)))
    end
    self.WantLast = want
    Drive.set("Guard", spot :: Vector3, top, false, false, want, if chasing then p.Chase else p.Drive)
    self:steerKeys(now, if turning then want else Drive.velocity("Guard"), want)
end

function Defense.steerKeys(self: any, now: number, moving: Vector3?, want: Vector3)
    local p: { [string]: any } = self.P or LEGIT
    local camera = workspace.CurrentCamera
    if not Court.canPress() or not camera or not moving then
        self.Sector = nil
        Court.holdKeys("Guard", nil)
        return
    end
    local speed = moving.Magnitude
    local current: number? = self.Sector
    if current == nil and speed < KEY_ON then
        return
    end
    if current ~= nil and speed < KEY_OFF and want.Magnitude < KEY_OFF then
        self.Sector = nil
        Court.holdKeys("Guard", nil)
        return
    end
    local forward = flat(camera.CFrame.LookVector)
    if forward.Magnitude < 0.01 or speed < 0.05 then
        return
    end
    forward = forward.Unit
    local right = Vector3.new(-forward.Z, 0, forward.X)
    local angle = math.atan2(moving:Dot(right), moving:Dot(forward))
    local sector = math.round(angle / SECTOR) % 8
    if current ~= nil and sector ~= current then
        local off = math.abs((angle - current * SECTOR + math.pi) % (2 * math.pi) - math.pi)
        local back = math.abs((sector - current + 4) % 8 - 4) >= 3
        if off < HOLD_ANGLE or now - (self.SectorAt or -math.huge) < (if back then p.KeyBack else p.KeyChange) * (self.KeyJitter or 1) then
            sector = current
        end
    end
    if sector ~= current then
        self.SectorAt = now
        self.KeyJitter = if p.Wander > 0 then random:NextNumber(0.8, 1.4) else 1
    end
    self.Sector = sector
    Court.holdKeys("Guard", KEYSETS[sector])
end

function Defense.stealOk(self: any, root: any, handlerRoot: any, handler: any): string?
    local toHandler = flat(handlerRoot.Position - root.Position)
    local length = toHandler.Magnitude
    if length < 0.5 then
        return nil
    end
    local direction = toHandler / length
    if self.Read("StealFacing") == true then
        local facing = flat(root.CFrame.LookVector):Dot(direction)
        if facing < 0.35 then
            return string.format("Only When Facing: you are not facing him (%.2f)", facing)
        end
    end
    if self.Read("AvoidFouls") == true then
        local action = handler:GetAttribute("Action")
        if action == "Shooting" or action == "Gathering" or action == "Layup" or action == "Dunking" then
            return "Avoid Fouls: he is " .. tostring(action)
        end
        if flat(handlerRoot.CFrame.LookVector):Dot(direction) > 0.6 then
            return "Avoid Fouls: you are behind him"
        end
    end
    return nil
end

local function closingSpeed(here: Vector3): number
    local best = 0
    local roots, foe, held, motion = Court.Roots, Court.Foe, Court.Ball, Court.Motion
    for index = 1, Court.Count do
        local velocity = motion[index]
        if foe[index] and held[index] and velocity then
            local away = flat(here - roots[index].Position)
            local length = away.Magnitude
            if length > 0.5 and length < 30 then
                local speed = flat(velocity):Dot(away / length)
                if speed > best then
                    best = speed
                end
            end
        end
    end
    return best
end

local PASSING: { [string]: boolean } = { Passing = true, Inbounding = true }

local function notLive(mine: any, root: any): boolean
    local chars, held = Court.Chars, Court.Ball
    local holders = if Court.HasBall and Court.carries(mine, root) then 1 else 0
    for index = 1, Court.Count do
        if held[index] then
            holders += 1
            if PASSING[chars[index]:GetAttribute("Action")] then
                return true
            end
        end
    end
    return holders ~= 1
end

local function teamHolds(root: any): boolean
    if Court.HasBall and Court.ballNear(root.Position, BALL_REACH) ~= false then
        return true
    end
    local foe, held = Court.Foe, Court.Ball
    for index = 1, Court.Count do
        if not foe[index] and held[index] then
            return true
        end
    end
    return false
end

function Defense.step(self: any, now: number, dt: number)
    local ok, why = pcall(self.run, self, now, dt)
    if not ok then
        self.Errors += 1
        self.LastError = tostring(why)
        pcall(self.reset, self)
    end
end

function Defense.run(self: any, now: number, dt: number)
    local mine, root = Court.Mine, Court.Root
    local read = self.Read
    local guardOn = read("AutoGuard") == true
    local stealOn = read("AutoSteal") == true
    self:learn(now)
    if mine ~= self.LastMine then
        self.LastMine = mine
        self:reset()
        self.Guarding = mine ~= nil and mine:GetAttribute("HoldingG") == true
        self.HoldAt = -math.huge
    end
    if not mine or not root or (not guardOn and not stealOn) then
        self.FaceWant = false
        if mine then
            self:setGuard(false, false, true)
            self:dropStance(mine, now, false)
        else
            self.Guarding = false
        end
        self.GuardOn = nil
        self.Handler = nil
        self.Target = nil
        self.InRange = nil
        self:rest()
        return
    end
    if (Court.Stopped or Court.Dead) and guardOn then
        if not self.Halted then
            self.Halted = true
            self.EngageFor = nil
            if self.Player then
                self.Player.WantSprint = 0
            end
        end
        if mine:GetAttribute("HoldingG") == true and not Court.HandsOff and now - self.HoldAt > 0.6 then
            self.Guarding = true
        end
        self.GuardOn = nil
        self.SeenTarget = nil
        self.FaceWant = false
        self.WantHold = false
        self.Target = nil
        self.Handler = nil
        self.InRange = nil
        self.Fast = false
        self:setGuard(false, false, true)
        self:dropStance(mine, now, false)
        self:rest()
        return
    end
    if self.Halted then
        self.Halted = false
        self.ResumeAt = now + random:NextNumber(0.35, 0.8)
    end
    if guardOn and now < (self.ResumeAt or 0) then
        self.Target = nil
        self.InRange = nil
        self.WantHold = false
        self.FaceWant = false
        self:rest()
        return
    end
    if Court.HandsOff then
        if guardOn and Court.walking(mine) then
            self.Halted = true
        end
        self.Guarding = mine:GetAttribute("HoldingG") == true and (guardOn or self.Owned == mine)
        local action = Court.Action
        if Court.walking(mine) or Court.Stopped or Court.Dead then
            self:dropStance(mine, now, true)
        elseif (action == "" or action == nil) and mine:GetAttribute("CanMove") == false then
            self:dropStance(mine, now, false)
        end
        self.GuardOn = nil
        self.SeenTarget = nil
        self.FaceWant = false
        self.WantHold = false
        self.Target = nil
        self.InRange = nil
        self:rest()
        return
    end
    local p: { [string]: any } = LEGIT
    if self.P ~= p then
        self.P = p
        self.EngageFor = nil
        self:rest()
    end
    local delay: number = (read("GuardDelay") or 200) / 1000
    local predict: number = (read("GuardPredict") or 60) / 100
    local here: Vector3 = root.Position
    local guardRange = read("GuardRange") or 0
    local moveOn = guardOn and read("GuardMove") == true
    self.MoveOn = moveOn
    local slack = if self.Following then FOLLOW_SLACK else 1
    local early = math.min(closingSpeed(here) * p.Anticipate, 6)
    local walkTo = if moveOn then guardRange * slack else 0
    local holdTo = (if self.Guarding then guardRange * 1.1 else guardRange) + early
    local search = math.max(walkTo, holdTo)
    local handler = if stealOn then nearest(here, math.huge, true, self.Handler) else nil
    self.Handler = handler
    local target: any = nil
    local benched = mine:GetAttribute("OnCourt") == false and mine:GetAttribute("InGame") == false
    if guardOn and not benched and not Court.Dead and not notLive(mine, root) and not teamHolds(root) then
        if read("GuardTarget") == Config.GUARD_NEAREST then
            if Court.FoeHeld then
                target = nearest(here, search, false, self.Target)
            end
        else
            target = nearest(here, search, true, self.Target)
        end
    end
    self.Target = target
    local guarding = false
    local chasing = false
    local facing = true
    if target then
        local theirRoot = Court.root(target)
        if theirRoot then
            local distance = (theirRoot.Position - here).Magnitude
            guarding = distance <= holdTo
            chasing = moveOn and distance <= walkTo
            if guarding and read("GuardFacing") == true then
                local toward = flat(theirRoot.Position - here)
                local length = toward.Magnitude
                if length > 0.5 then
                    facing = flat(root.CFrame.LookVector):Dot(toward / length) >= (if self.Guarding then 0 else FACING)
                end
            end
        end
    end
    local speed = if target and self.SeenFor == target then self.Velocity.Magnitude else 0
    local fast = moveOn and (speed > FAST_ON or (self.Fast == true and speed > FAST_OFF))
    self.Fast = fast
    fast = fast and (self.Cutting == true or (self.Front or 0) < 0.5)
    self.FaceWant = guarding and not facing and not fast
    local holding = guarding and facing and not fast
    self.WantHold = holding
    if self.Guarding and mine:GetAttribute("HoldingG") == false and now - self.HoldAt > RESEND_MIN then
        self.Guarding = false
        self.Stats.Resyncs += 1
    end
    local action0 = Court.Action
    local canPress = Court.free(mine) and (action0 == "" or action0 == nil)
    if holding and self.SeenTarget ~= target then
        self.SeenTarget = target
        local switched = self.GuardOn ~= nil or now - (self.DroppedAt or -math.huge) < 1.5
        local scale = math.clamp(delay / 0.2, 0, 3)
        local pickup = (PICKUP_MIN + random:NextNumber() * (PICKUP_MAX - PICKUP_MIN)) * p.Pickup * scale
        self.PressAt = now + (if switched then pickup else 0)
    end
    if not holding then
        if self.GuardOn ~= nil then
            self.DroppedAt = now
        end
        self.GuardOn = nil
        self.SeenTarget = nil
        if target == nil or not moveOn or not self.Guarding or now - self.GuardAt > G_KEEP then
            self:setGuard(false, false, target == nil)
        end
    elseif self.Recovering and (not moveOn or (self.Front or 0) < 0) then
        if self.Guarding and (not moveOn or now - self.GuardAt > G_KEEP) then
            self:setGuard(false)
        end
    elseif canPress and now >= (self.PressAt or 0) then
        local stale = self.GuardOn ~= target or not self.Guarding or now - self.GuardAt > REFRESH
        if stale and self:setGuard(true, true) then
            self.GuardOn, self.GuardAt = target, now
            self.Stats.Presses += 1
        end
    end
    self:follow(mine, root, if chasing then target else nil, now, dt, delay, predict)
    if not stealOn then
        self.InRange = nil
        return
    end
    if not handler then
        self.InRange = nil
        return
    end
    self:steal(now, mine, root, here, handler)
end

local function isBot(character: any): boolean
    return Court.bot(character) or players:FindFirstChild(character.Name) == nil
end

function Defense.steal(self: any, now: number, mine: any, root: any, here: Vector3, handler: any): string?
    local read = self.Read
    local handlerRoot = Court.root(handler)
    if not handlerRoot then
        self.InRange = nil
        return "no root part on the ball handler"
    end
    local distance = (handlerRoot.Position - here).Magnitude
    local range = read("StealRange") or 0
    if distance > range then
        self.InRange = nil
        return string.format("out of Steal Range, %.1f studs of %d", distance, range)
    end
    if self.InRange ~= handler then
        self.InRange = handler
        self.InRangeAt = now
        self.React = REACT_MIN + random:NextNumber() * (REACT_MAX - REACT_MIN)
    end
    if now - self.InRangeAt < self.React then
        return nil
    end
    local handlerAction = handler:GetAttribute("Action")
    local inHands = Court.ballNear(handlerRoot.Position, BALL_REACH) ~= false
    if not Court.holds(handler) or not inHands then
        self.StillSince = now
        return "the ball is not in his hands"
    end
    local bot = isBot(handler)
    if bot then
        if type(handlerAction) == "string" and BOT_BUSY[handlerAction] then
            return "the bot is busy: " .. handlerAction
        end
    else
        local spot = flat(handlerRoot.Position)
        if self.StillFor ~= handler or not self.Anchor then
            self.StillFor = handler
            self.Anchor = spot
            self.StillSince = now
        end
        if (spot - self.Anchor).Magnitude > STILL_DRIFT then
            self.Anchor = spot
            self.StillSince = now
        end
        local motion = handlerRoot.AssemblyLinearVelocity
        for index = 1, Court.Count do
            if Court.Chars[index] == handler then
                motion = Court.Motion[index] or motion
                break
            end
        end
        local planar = Vector3.new(motion.X, 0, motion.Z)
        local speed = planar.Magnitude
        if speed >= STILL_SPEED then
            self.StillSince = now
            if read("StealAlways") ~= true then
                return string.format("he is moving, %.1f studs/s", speed)
            end
            if handlerAction ~= "" and handlerAction ~= nil and handlerAction ~= "Dribbling" then
                return "his Action is " .. tostring(handlerAction)
            end
            local predicted = flat(handlerRoot.Position + planar * 0.18 - here)
            local reach = predicted.Magnitude
            if reach > range * 0.9 then
                return string.format("moving, out of reach at %.1f studs", reach)
            end
            if reach > 0.5 then
                local toward = predicted / reach
                if flat(root.CFrame.LookVector):Dot(toward) < 0.45 then
                    return "moving, you do not face where he is going"
                end
                if planar:Dot(toward) > 10 then
                    return "moving, he runs away from you"
                end
            end
        else
            if handlerAction ~= "" and handlerAction ~= nil then
                self.StillSince = now
                return "his Action is " .. tostring(handlerAction)
            end
            if now - self.StillSince < STILL_TIME then
                return "waiting for him to stand still"
            end
        end
    end
    local action = Court.Action
    if action ~= "" and action ~= nil then
        return "your Action is " .. tostring(action)
    end
    if not Court.free(mine) then
        return "you cannot move right now"
    end
    if Court.Dead or Court.Stopped then
        return "dead ball"
    end
    if now - self.LastSteal < self.StealWait then
        return nil
    end
    local why = self:stealOk(root, handlerRoot, handler)
    if why then
        return why
    end
    self.LastSteal = now
    self.StealWait = STEAL_COOLDOWN_MIN + random:NextNumber() * (STEAL_COOLDOWN_MAX - STEAL_COOLDOWN_MIN)
    Court.fire("Steal", STEAL_FORMS, stealing, nil, mine)
    return nil
end

function Defense.shutdown(self: any)
    local mine = Court.mine()
    local stuck = mine ~= nil and self.Owned == mine and mine:GetAttribute("HoldingG") == true
    pcall(self.setGuard, self, false, stuck, true)
    pcall(self.reset, self)
end

return Defense
end
modules["drive"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local Drive = {}

type Map = { [string]: any }

local LIMIT = 27
local TURN = 140
local USER_SPEED = 2.5
local FRESH = 0.12

local PROFILES: { [string]: Map } = {
    Block = { Priority = 4, Accel = 60, Base = 8, Gain = 4, Stop = 0.25, Resume = 0.4 },
    Dunk = { Priority = 3, Accel = 38, Base = 6, Gain = 1.6, Stop = 2, Resume = 4 },
    Guard = { Priority = 2, Accel = 75, Brake = 200, Base = 1.5, Gain = 5, Stop = 0.8, Resume = 1.6, Direct = true, Turn = math.rad(280) },
    Magnet = { Priority = 1, Accel = 60, Base = 5, Gain = 3, Stop = 1, Resume = 1.5 },
    Queue = { Priority = 0, Accel = 60, Base = 5, Gain = 3, Stop = 1, Resume = 1.5 },
}

local owner: string? = nil
local goal = Vector3.zero
local topSpeed = 0
local useKey = false
local forced = false
local setAt = -math.huge
local pace: number? = nil
local moving = false
local last: Vector3? = nil
local lastAt = -math.huge
local userAt = -math.huge
local feed: Vector3? = nil
local seenNative = 0
local seenAt = -math.huge
local tuning: Map? = nil

function Drive.set(name: string, target: Vector3, speed: number, key: boolean, force: boolean, match: Vector3?, tune: Map?)
    local now = os.clock()
    local current = owner
    if current and current ~= name and now - setAt < FRESH and PROFILES[current].Priority > PROFILES[name].Priority then
        return
    end
    if current ~= name then
        moving = false
        pace = nil
    end
    owner = name
    goal = target
    topSpeed = speed
    useKey = key
    forced = force
    feed = match
    tuning = tune
    setAt = now
end

function Drive.clear(name: string)
    if owner == name then
        owner = nil
    end
end

function Drive.moving(name: string): boolean
    return owner == name and moving
end

function Drive.velocity(name: string): Vector3?
    if owner == name and moving then
        return last
    end
    return nil
end

function Drive.since(now: number): number
    return now - lastAt
end

function Drive.active(): boolean
    return owner ~= nil and moving
end

local function halt(mover: any, hands: boolean?)
    local keyed = Court.Held or os.clock() - Court.KeysOff < FRESH
    moving = false
    pace = nil
    Court.hold("Drive", false)
    local written = last
    if written and hands then
        last = nil
    elseif written then
        last = nil
        local steering = Court.Mine ~= nil and Court.steering(Court.Mine)
        if mover and not steering and (mover.Velocity - written).Magnitude < 0.05 then
            mover.Velocity = Vector3.zero
        elseif mover and keyed and not (Court.Mine and Court.steering(Court.Mine)) then
            if mover.Velocity.Magnitude > written.Magnitude + 1 then
                mover.Velocity = written
            end
        end
    end
end

function Drive.begin(now: number)
    local _, mover = Court.proxy()
    if not mover then
        Court.UserMoving = false
        return
    end
    if not Court.Keys and now - Court.KeysOff > 0.3 and not Court.typing() then
        local incoming = mover.Velocity
        local x, z = incoming.X, incoming.Z
        local speed = math.sqrt(x * x + z * z)
        if speed > (if Court.TouchOnly then USER_SPEED * 2.4 else USER_SPEED) then
            local written = last
            local own = false
            if written and now - lastAt <= FRESH then
                local size = written.Magnitude
                own = size > 0.5 and speed <= size * 1.25 + 0.5 and x * written.X + z * written.Z >= 0.8 * speed * size
            end
            if not own then
                userAt = now
            end
        end
    end
    Court.UserMoving = now - userAt < 0.25
end

function Drive.finish(now: number, dt: number)
    local part, mover = Court.proxy()
    local name = owner
    local live = name ~= nil and now - setAt < FRESH and part ~= nil and mover ~= nil
    if live and not forced then
        local mine = Court.Mine
        live = mine ~= nil and not Court.steering(mine)
    end
    if Court.Forced or Court.HandsOff or (Court.Mine ~= nil and Court.handsOff(Court.Mine)) then
        owner = nil
        halt(mover, true)
        return
    end
    if Court.Stopped and name ~= "Queue" then
        owner = nil
        halt(mover)
        return
    end
    if not live or not name or not part or not mover then
        halt(mover)
        return
    end
    local profile = PROFILES[name]
    if profile.Direct then
        local want = feed or Vector3.zero
        local wx, wz = want.X, want.Z
        local native: Vector3 = mover.Velocity
        local nativeSpeed = math.sqrt(native.X * native.X + native.Z * native.Z)
        if Court.Keys and nativeSpeed > 4 and (not last or (native - last).Magnitude > 0.05) then
            seenNative, seenAt = nativeSpeed, now
        end
        local cap = math.min(topSpeed, LIMIT)
        if Court.Keys and now - seenAt < 0.5 and not (tuning and tuning.Free) then
            cap = math.min(cap, seenNative + 0.3)
        end
        local wantSize = math.sqrt(wx * wx + wz * wz)
        if wantSize > cap then
            wx, wz = wx / wantSize * cap, wz / wantSize * cap
            wantSize = cap
        end
        local velocity = part.AssemblyLinearVelocity
        local vx, vz = velocity.X, velocity.Z
        local stepX, stepZ = wx - vx, wz - vz
        local span = math.min(dt, 0.05)
        local before = math.sqrt(vx * vx + vz * vz)
        if before > 2 then
            local ux, uz = vx / before, vz / before
            local along = stepX * ux + stepZ * uz
            local px, pz = stepX - ux * along, stepZ - uz * along
            local side = math.sqrt(px * px + pz * pz)
            local sideMost = before * ((tuning and tuning.Turn) or profile.Turn) * span
            if side > sideMost then
                px, pz = px / side * sideMost, pz / side * sideMost
            end
            stepX, stepZ = ux * along + px, uz * along + pz
        end
        local step = math.sqrt(stepX * stepX + stepZ * stepZ)
        local most = (if wantSize < 0.05 and profile.Brake then profile.Brake else ((tuning and tuning.Accel) or profile.Accel)) * span
        if step > most then
            stepX, stepZ = stepX / step * most, stepZ / step * most
        end
        local nx, nz = vx + stepX, vz + stepZ
        local after = math.sqrt(nx * nx + nz * nz)
        if after > cap then
            nx, nz = nx / after * cap, nz / after * cap
            after = cap
        end
        local write = Vector3.new(nx, 0, nz)
        if wantSize < 0.05 and after < 0.4 then
            if not Court.Keys then
                halt(mover)
                return
            end
            write = Vector3.zero
            after = 0
        end
        moving = true
        pace = after
        mover.Velocity = write
        last = write
        lastAt = now
        Court.hold("Drive", false)
        return
    end
    local position = part.Position
    local dx, dz = goal.X - position.X, goal.Z - position.Z
    local away = math.sqrt(dx * dx + dz * dz)
    local match = feed
    if match and profile.Follow then
        local mx, mz = match.X, match.Z
        local matchSpeed = math.sqrt(mx * mx + mz * mz)
        if matchSpeed < 1 and away <= profile.Stop then
            halt(mover)
            return
        end
        local top = topSpeed
        local native: Vector3 = mover.Velocity
        local nativeSpeed = math.sqrt(native.X * native.X + native.Z * native.Z)
        if useKey and Court.Held and nativeSpeed > 4 and (not last or (native - last).Magnitude > 0.05) then
            seenNative, seenAt = nativeSpeed, now
        end
        local nativeCap = math.huge
        if useKey and now - seenAt < 0.5 then
            nativeCap = seenNative + 0.3
            top = math.min(top, nativeCap)
        end
        local pull = profile.Follow * math.min(away, 6)
        local wantX = mx + (if away > 0.05 then dx / away * pull else 0)
        local wantZ = mz + (if away > 0.05 then dz / away * pull else 0)
        local want = math.sqrt(wantX * wantX + wantZ * wantZ)
        local cap = math.min(top, LIMIT)
        if want > cap then
            wantX, wantZ = wantX / want * cap, wantZ / want * cap
        end
        local velocity = part.AssemblyLinearVelocity
        local stepX, stepZ = wantX - velocity.X, wantZ - velocity.Z
        local step = math.sqrt(stepX * stepX + stepZ * stepZ)
        local most = profile.Accel * math.min(dt, 0.05)
        if step > most then
            stepX, stepZ = stepX / step * most, stepZ / step * most
        end
        local write = Vector3.new(velocity.X + stepX, 0, velocity.Z + stepZ)
        local size = write.Magnitude
        if size > nativeCap then
            write = write * (nativeCap / size)
        end
        moving = true
        pace = write.Magnitude
        mover.Velocity = write
        last = write
        lastAt = now
        Court.hold("Drive", useKey)
        return
    end
    if moving then
        if away <= profile.Stop then
            moving = false
        end
    elseif away > profile.Resume then
        moving = true
    end
    if not moving then
        halt(mover)
        return
    end
    local velocity = part.AssemblyLinearVelocity
    local current = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
    local speed = math.max(pace or current, current)
    local top = topSpeed
    local native: Vector3 = mover.Velocity
    local nativeSpeed = math.sqrt(native.X * native.X + native.Z * native.Z)
    if useKey and Court.Held and nativeSpeed > 4 and (not last or (native - last).Magnitude > 0.05) then
        top = math.min(top, nativeSpeed + 0.3)
    end
    speed = math.min(speed + profile.Accel * math.min(dt, 0.05), top)
    pace = speed
    local scale = math.min(speed, profile.Base + away * profile.Gain, LIMIT) / away
    local write = Vector3.new(dx * scale, 0, dz * scale)
    local before = part.AssemblyLinearVelocity
    local change = Vector3.new(write.X - before.X, 0, write.Z - before.Z)
    local most = TURN * math.min(dt, 0.05)
    if change.Magnitude > most then
        write = Vector3.new(before.X, 0, before.Z) + change.Unit * most
    end
    mover.Velocity = write
    last = write
    lastAt = now
    if useKey then
        Court.hold("Drive", true)
    else
        Court.hold("Drive", false)
    end
end

function Drive.stop()
    owner = nil
    local _, mover = Court.proxy()
    local mine = Court.mine()
    halt(mover, mine ~= nil and Court.handsOff(mine))
end

return Drive
end
modules["enhancer"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local Enhancer = {}
Enhancer.__index = Enhancer

local LIMIT = 0.25

function Enhancer.new(read: (string) -> any): any
    return setmetatable({ Read = read }, Enhancer)
end

function Enhancer.step(self: any, glide: any?)
    local mine = Court.Mine
    local part = Court.proxy()
    local amount = math.min(tonumber(self.Read("DribbleEnhancerAmount")) or 0, LIMIT)
    if self.Read("DribbleEnhancer") ~= true or amount <= 0 or not mine or not part or Court.HandsOff or Court.Stopped
        or mine:GetAttribute("Action") ~= "Dribbling" or mine:GetAttribute("CanMove") == true
        or mine:GetAttribute("Stunned") == true or (glide and glide.Wrote) then
        return
    end
    local velocity: Vector3 = part.AssemblyLinearVelocity
    if velocity.Magnitude <= 0 then
        return
    end
    part.CFrame += velocity.Unit * amount
end

function Enhancer.shutdown(self: any) end

return Enhancer
end
modules["env"] = function(...)

local Env = {}

local httpService: any = game:GetService("HttpService")

local function pick(value: any): any
    return if type(value) == "function" then value else nil
end

local globals: any = nil
if type(getgenv) == "function" then
    local ok, env = pcall(getgenv)
    if ok and type(env) == "table" then
        globals = env
    end
end
if type(globals) ~= "table" then
    globals = if type(_G) == "table" then _G else {}
end

Env.G = globals
Env.hookmetamethod = pick(hookmetamethod)
Env.newcclosure = pick(newcclosure)
Env.clonefunction = pick(clonefunction)
Env.restorefunction = pick(restorefunction)
Env.getnamecallmethod = pick(getnamecallmethod)
Env.getrawmetatable = pick(getrawmetatable)
Env.setreadonly = pick(setreadonly)
Env.checkcaller = pick(checkcaller)
Env.keypress = pick(keypress)
Env.keyrelease = pick(keyrelease)
Env.filtergc = pick(filtergc)
Env.gethui = pick(gethui)
Env.getgc = pick(getgc)
Env.setidentity = pick(setthreadidentity) or pick(set_thread_identity) or pick(setidentity)
Env.getidentity = pick(getthreadidentity) or pick(get_thread_identity) or pick(getidentity)

local canRead = type(isfile) == "function" and type(readfile) == "function"
local canWrite = type(writefile) == "function"

function Env.get(name: string): any
    return globals[name]
end

function Env.set(name: string, value: any)
    globals[name] = value
end

local function readJson(path: string): any
    if not isfile(path) then
        return nil
    end
    return httpService:JSONDecode(readfile(path))
end

function Env.readJson(path: string): any
    if not canRead then
        return nil
    end
    local ok, value = pcall(readJson, path)
    return if ok and type(value) == "table" then value else nil
end

local function writeJson(path: string, value: any)
    writefile(path, httpService:JSONEncode(value))
end

function Env.writeJson(path: string, value: any): boolean
    if not canWrite then
        return false
    end
    return (pcall(writeJson, path, value))
end

return Env
end
modules["esp"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Config: typeof(require("./config")) = import("config")

local Esp = {}
Esp.__index = Esp

type Map = { [string]: any }

local LIFT = Vector3.new(0, 3.4, 0)
local DROP = Vector3.new(0, 2.8, 0)
local BAR_HEIGHT = 3
local TRACK = Color3.fromRGB(30, 32, 38)
local SEGMENTS = 32
local OFF_SCREEN = 220

local circleX: { number } = table.create(SEGMENTS + 1)
local circleZ: { number } = table.create(SEGMENTS + 1)
for index = 0, SEGMENTS do
    local angle = index / SEGMENTS * math.pi * 2
    circleX[index + 1] = math.cos(angle)
    circleZ[index + 1] = math.sin(angle)
end
local points: { Vector3 } = table.create(SEGMENTS + 1)

local function tint(read: (string) -> any, flag: string): Color3
    local color: any = read(flag)
    local kind = typeof(color)
    return if kind == "Color3" then color else Config.DEFAULTS[flag]
end

function Esp.new(read: (string) -> any): any
    return setmetatable({ Read = read, Labels = setmetatable({}, { __mode = "k" }) :: any }, Esp)
end

local function label(labels: { [any]: Map }, character: any, holder: boolean): string
    local entry = labels[character]
    if not entry then
        entry = {}
        labels[character] = entry
    end
    local role = character:GetAttribute("Position")
    if entry.Text and entry.Role == role and entry.Holder == holder and entry.Name == character.Name then
        return entry.Text
    end
    local text = if role then string.format("%s  ·  %s", character.Name, tostring(role)) else character.Name
    if holder then
        text = "● " .. text
    end
    entry.Text = text
    entry.Role = role
    entry.Holder = holder
    entry.Name = character.Name
    return text
end

local function floorRing(canvas: any, center: Vector3, color: Color3, alpha: number)
    for index = 1, SEGMENTS + 1 do
        points[index] = Vector3.new(center.X + circleX[index] * 1.8, center.Y, center.Z + circleZ[index] * 1.8)
    end
    canvas.worldPath(points, color, 0.15 * alpha, 6)
    canvas.worldPath(points, color, 0.8 * alpha, 2)
end

local function segments(labels: { [any]: Map }, character: any, holder: boolean, color: Color3): any
    local entry = labels[character]
    if not entry then
        entry = {}
        labels[character] = entry
    end
    local role = character:GetAttribute("Position")
    if entry.Runs and entry.RunRole == role and entry.RunHolder == holder and entry.RunColor == color and entry.RunName == character.Name then
        return entry.Runs
    end
    local runs: { any } = { { Text = character.Name, Color = color } }
    if role then
        runs[2] = { Text = tostring(role), Color = "Sub" }
    end
    local built = { runs }
    entry.Runs, entry.RunRole, entry.RunHolder, entry.RunColor, entry.RunName = built, role, holder, color, character.Name
    return built
end

function Esp.draw(self: any, canvas: any, chip: any?)
    local read = self.Read
    local root = Court.Root
    if read("Esp") ~= true or not canvas or not root then
        return
    end
    local here: Vector3 = root.Position
    local maxDistance = read("EspDistance") or 300
    local showTeam = read("EspTeam") == true
    local showStamina = read("EspStamina") == true
    local size = read("EspTextSize") or 13
    local background = read("EspBackground") or 0.2
    local enemyColor = tint(read, "ColorEnemy")
    local teamColor = tint(read, "ColorTeam")
    local holderColor = tint(read, "ColorHolder")
    local backColor = tint(read, "ColorBackground")
    local onlyBall = read("EspBallOnly") == true
    local opacity = math.clamp(tonumber(read("ContestOpacity")) or 0.85, 0.1, 1)
    local chars, roots, foe, carry = Court.Chars, Court.Roots, Court.Foe, Court.Carry
    local margin = OFF_SCREEN * math.max(1, size / 13)
    local viewW, viewH = math.huge, math.huge
    pcall(function()
        local view = workspace.CurrentCamera.ViewportSize
        viewW, viewH = view.X + margin, view.Y + margin
    end)
    local labels = self.Labels
    for index = 1, Court.Count do
        local enemy = foe[index]
        local holder = carry[index]
        local other = roots[index]
        if (enemy or showTeam) and (holder or not onlyBall) and other.Parent ~= nil then
            local where: Vector3 = other.Position
            local distance = (where - here).Magnitude
            if distance <= maxDistance then
                local fade = math.clamp((maxDistance - distance) / (maxDistance * 0.2), 0, 1)
                local color = if holder then holderColor elseif enemy then enemyColor else teamColor
                if holder then
                    floorRing(canvas, where - DROP, holderColor, fade)
                end
                local point, depth = canvas.project(where + LIFT)
                if point and depth > 0 and point.X > -margin and point.Y > -margin and point.X < viewW and point.Y < viewH then
                    local character = chars[index]
                    local stamina = if showStamina then character:GetAttribute("Stamina") else nil
                    if chip then
                        local runs = segments(labels, character, holder, color)
                        local entry = labels[character]
                        local name = character.Name
                        if entry.KeyName ~= name then
                            entry.KeyName, entry.Key = name, "esp:" .. name
                        end
                        local bar: any = nil
                        if type(stamina) == "number" then
                            bar = entry.Bar or {}
                            entry.Bar = bar
                            bar.Value, bar.Color = math.clamp(stamina / 100, 0, 1), color
                        end
                        chip(entry.Key, point, runs, fade * opacity, size / 13, bar)
                    else
                        canvas.label(point, size, color, label(labels, character, holder), backColor, background * fade)
                        if type(stamina) == "number" then
                            local share = math.clamp(stamina / 100, 0, 1)
                            local width = math.max(size * 3.2, 34)
                            local corner = Vector2.new(point.X - width / 2, point.Y + size * 0.75 + 2)
                            canvas.filledRect(corner, Vector2.new(width, BAR_HEIGHT), TRACK, 0.7 * fade)
                            canvas.filledRect(corner, Vector2.new(width * share, BAR_HEIGHT), color, 0.9 * fade)
                        end
                    end
                end
            end
        end
    end
end

return Esp
end
modules["extras"] = function(...)

local import: (string) -> any = ...
local Config: typeof(require("./config")) = import("config")
local Court: typeof(require("./court")) = import("court")
local Drive: typeof(require("./drive")) = import("drive")

local Extras = {}
Extras.__index = Extras

type Map = { [string]: any }

local players: any = game:GetService("Players")
local flat = Court.flat

local SPOT_RANGE = 7.5
local SPOT_EVERY = 0.4
local SPOT_RETRY = 2
local SPOT_TRIES = 3
local QUEUE_DELAY = 2
local QUEUE_WINDOW = 20
local ANKLE_COOLDOWN = 1.8
local ANKLE_RANGE = 5.5
local ANKLE_LEAN = 5

function Extras.new(read: (string) -> any): any
    return setmetatable({
        Read = read,
        SpotAt = 0,
        JoinedAt = -math.huge,
        LastPad = nil :: Map?,
        WasInGame = false,
        QueueAt = nil :: number?,
        AnkleAt = -math.huge,
    }, Extras)
end

local function attribute(name: string): any
    local mine = Court.Mine
    local value = if mine then mine:GetAttribute(name) else nil
    if value == nil then
        local player = players.LocalPlayer
        local character = if player then player.Character else nil
        if character then
            value = character:GetAttribute(name)
        end
    end
    return value
end

local function padPart(item: any): any?
    if item:IsA("BasePart") then
        return item
    end
    local circle = item:FindFirstChild("Circle")
    return if circle and circle:IsA("BasePart") then circle else nil
end

function Extras.nearestPad(self: any): (Map?, Vector3?)
    local root = Court.Root
    local map = workspace:FindFirstChild("Map")
    local courts = if map then map:FindFirstChild("Courts") else nil
    if not root or not courts then
        return nil, nil
    end
    local here: Vector3 = root.Position
    local best: Map? = nil
    local bestPosition: Vector3? = nil
    local bestDistance = math.huge
    for _, court in courts:GetChildren() do
        local spots = court:FindFirstChild("Spots")
        if spots then
            for _, kind in spots:GetChildren() do
                if kind.Name ~= "Squad" then
                    for _, item in kind:GetChildren() do
                        local part = padPart(item)
                        if part then
                            local distance = flat(here - part.Position).Magnitude
                            if distance < SPOT_RANGE and distance < bestDistance then
                                bestDistance = distance
                                best = { Court = court.Name, SpotType = kind.Name, SpotIndex = item.Name }
                                bestPosition = part.Position
                            end
                        end
                    end
                end
            end
        end
    end
    return best, bestPosition
end

function Extras.joinSpot(self: any, pad: Map): boolean
    local folder = Court.service("SpotService")
    local remote = if folder then folder:FindFirstChild("JoinSpot") else nil
    if not remote then
        return false
    end
    self.JoinedAt = os.clock()
    self.LastPad = pad
    return Court.send(remote, pad)
end

function Extras.spots(self: any, now: number)
    local read = self.Read
    local spotOn = read("AutoSpot") == true
    local queueOn = read("AutoQueue") == true
    if not spotOn and not queueOn then
        self.QueueAt = nil
        self.WalkTo = nil
        return
    end
    local inGame = attribute("InGame") == true
    if self.WasInGame and not inGame and queueOn then
        self.QueueAt = now + QUEUE_DELAY
    end
    self.WasInGame = inGame
    if now < self.SpotAt then
        return
    end
    self.SpotAt = now + SPOT_EVERY
    if inGame or attribute("OnCourt") == true then
        self.WalkTo = nil
        return
    end
    local onSpot = attribute("OnSpot") == true
    local pad, padPosition = self:nearestPad()
    if onSpot then
        if pad then
            self.LastPad = pad
            self.LastPadPosition = padPosition
        end
        self.QueueAt = nil
        self.WalkTo = nil
        self.FailedPad = nil
        self.Fails = 0
        return
    end
    if not pad then
        self.FailedPad = nil
        self.Fails = 0
    end
    local queueing = false
    local queued: number? = self.QueueAt
    if queueOn and queued and now >= queued then
        if now - queued > QUEUE_WINDOW or not self.LastPad then
            self.QueueAt = nil
        else
            queueing = true
        end
    end
    if queueing and not pad then
        self.WalkTo = self.LastPadPosition
        return
    end
    self.WalkTo = nil
    if not pad or not (spotOn or queueing) or now - self.JoinedAt < SPOT_RETRY then
        return
    end
    local key = pad.Court .. pad.SpotType .. pad.SpotIndex
    if key == self.FailedPad and (self.Fails or 0) >= SPOT_TRIES then
        return
    end
    self.Fails = if key == self.FailedPad then (self.Fails or 0) + 1 else 1
    self.FailedPad = key
    self.LastPadPosition = padPosition
    self:joinSpot(pad)
end

function Extras.walk(self: any)
    local target: Vector3? = self.WalkTo
    local root = Court.Root
    if not target or not root or self.Read("AutoQueue") ~= true or Court.HandsOff then
        if self.Walking then
            self.Walking = false
            Drive.clear("Queue")
        end
        return
    end
    self.Walking = true
    Drive.set("Queue", Vector3.new(target.X, root.Position.Y, target.Z), 14, true, false)
end

function Extras.ankle(self: any, now: number)
    if self.Read("AutoAnkle") ~= true or now - self.AnkleAt < ANKLE_COOLDOWN then
        return
    end
    local mine, root = Court.Mine, Court.Root
    if not mine or not root or not Court.HasBall or Court.HandsOff then
        return
    end
    local action = Court.Action
    if (action ~= "" and action ~= nil) or not Court.free(mine) or mine:GetAttribute("Debounce") == true then
        return
    end
    local distance = Court.rimDistance(root.Position)
    if distance and distance < 8 then
        return
    end
    local look = flat(root.CFrame.LookVector)
    if look.Magnitude < 0.1 then
        return
    end
    look = look.Unit
    local right = Vector3.new(-look.Z, 0, look.X)
    local here: Vector3 = root.Position
    local lean: number? = nil
    local chars, roots, foe = Court.Chars, Court.Roots, Court.Foe
    for index = 1, Court.Count do
        if foe[index] then
            local offset = flat(roots[index].Position - here)
            local gap = offset.Magnitude
            if gap < ANKLE_RANGE and gap > 0.5 and look:Dot(offset / gap) > 0.5 then
                local velocity = Court.Motion[index] or flat(roots[index].AssemblyLinearVelocity)
                local side = velocity:Dot(right)
                local guarding = chars[index]:GetAttribute("HoldingG") == true
                if math.abs(side) >= ANKLE_LEAN and (guarding or math.abs(side) >= ANKLE_LEAN + 2) then
                    lean = side
                end
            end
        end
    end
    if not lean then
        return
    end
    local remote = Court.input("Dribble")
    if not remote then
        return
    end
    local hand = if mine:GetAttribute("Hand") == "L" then "L" else "R"
    local goRight = lean < 0
    local move = if (hand == "R" and not goRight) or (hand == "L" and goRight) then "Crossover" else "Hesitation"
    local keys = Config.MOVE_INPUTS[move]
    if not keys then
        return
    end
    self.AnkleAt = now
    local heading = (look + right * (if goRight then 0.8 else -0.8)).Unit
    local sprint = Court.sprintHeld() or mine:GetAttribute("Sprinting") == true
    Court.send(remote, keys[hand], sprint, heading)
end

function Extras.step(self: any, now: number)
    pcall(self.spots, self, now)
    pcall(self.walk, self)
    pcall(self.ankle, self, now)
end

function Extras.shutdown(self: any)
    self.WalkTo = nil
    if self.Walking then
        self.Walking = false
        Drive.clear("Queue")
    end
end

return Extras
end
modules["floor"] = function(...)

local import: (string) -> any = ...
local Env: typeof(require("./env")) = import("env")

local Floor = {}
Floor.__index = Floor

local KEEP = "__OkloFloorFolder"
local THICK = 0.02
local EDGE = 0.22
local LINE_LIFT = 0.03
local FLAT = CFrame.Angles(-math.pi / 2, 0, 0)
local ARC_PHASE = -math.pi / 2

type Item = { Object: any, Last: { [string]: any }, Used: boolean }

local function holder(): any?
    local hui = Env.gethui
    if hui then
        local ok, folder = pcall(hui)
        if ok and folder then
            return folder
        end
    end
    local ok, core = pcall(game.GetService, game, "CoreGui")
    return if ok then core else nil
end

function Floor.new(): any?
    local previous = Env.get(KEEP)
    if previous then
        pcall(function()
            previous:Destroy()
        end)
        Env.set(KEEP, nil)
    end
    local parent = holder()
    local ok, anchor = pcall(function(): any
        return workspace.Terrain
    end)
    if not parent or not ok or not anchor then
        return nil
    end
    local made, folder = pcall(function(): any
        local item = Instance.new("Folder")
        item.Name = "OkloFloor"
        item.Parent = parent
        return item
    end)
    if not made or not folder then
        return nil
    end
    Env.set(KEEP, folder)
    local inverse = CFrame.new()
    pcall(function()
        inverse = anchor.CFrame:Inverse()
    end)
    return setmetatable({ Folder = folder, Anchor = anchor, Inverse = inverse, Items = {} :: { [string]: Item }, Groups = {} :: { [string]: any } }, Floor)
end

local function put(item: Item, property: string, value: any)
    if item.Last[property] ~= value then
        item.Last[property] = value
        item.Object[property] = value
    end
end

function Floor.get(self: any, key: string, class: string): Item?
    local item: Item? = self.Items[key]
    if item then
        item.Used = true
        return item
    end
    local ok, object = pcall(function(): any
        local made = Instance.new(class)
        made.Adornee = self.Anchor
        made.AlwaysOnTop = false
        made.ZIndex = 1
        made.Parent = self.Folder
        return made
    end)
    if not ok or not object then
        return nil
    end
    local made: Item = { Object = object, Last = {}, Used = true }
    self.Items[key] = made
    return made
end

local function place(self: any, item: Item, world: CFrame)
    put(item, "CFrame", self.Inverse * world)
end

function Floor.start(self: any)
    for _, item in self.Items do
        item.Used = false
    end
end

function Floor.finish(self: any)
    for _, item in self.Items do
        put(item, "Visible", item.Used)
    end
end

function Floor.disc(self: any, key: string, x: number, y: number, z: number, radius: number, color: Color3, alpha: number, inner: number?)
    local item = self:get(key, "CylinderHandleAdornment")
    if not item then
        return
    end
    put(item, "Height", THICK)
    put(item, "Radius", radius)
    put(item, "InnerRadius", inner or 0)
    put(item, "Angle", 360)
    put(item, "Color3", color)
    put(item, "Transparency", 1 - alpha)
    place(self, item, CFrame.new(x, y, z) * FLAT)
end

function Floor.arc(self: any, key: string, center: Vector3, front: Vector3, inner: number, outer: number, y: number, color: Color3, alpha: number)
    local item = self:get(key, "CylinderHandleAdornment")
    if not item then
        return
    end
    put(item, "Height", THICK)
    put(item, "Radius", outer)
    put(item, "InnerRadius", math.max(inner, 0))
    put(item, "Angle", 180)
    put(item, "Color3", color)
    put(item, "Transparency", 1 - alpha)
    local yaw = math.atan2(-front.Z, front.X) + ARC_PHASE
    place(self, item, CFrame.new(center.X, y, center.Z) * CFrame.Angles(0, yaw, 0) * FLAT)
end

function Floor.ring(self: any, key: string, x: number, y: number, z: number, radius: number, color: Color3, fill: number, line: number)
    self:disc(key .. "~f", x, y, z, radius, color, fill)
    self:disc(key .. "~o", x, y + LINE_LIFT, z, radius, color, line, math.max(radius - EDGE, 0))
end

function Floor.zone(self: any, key: string, center: Vector3, front: Vector3, inner: number, outer: number, y: number, color: Color3, fill: number, line: number)
    self:arc(key .. "~f", center, front, inner, outer, y, color, fill)
    local top = y + LINE_LIFT
    self:arc(key .. "~a", center, front, math.max(outer - EDGE, inner), outer, top, color, line)
    if inner > EDGE * 2 then
        self:arc(key .. "~b", center, front, inner, inner + EDGE, top, color, line)
    end
    local length = outer - inner
    for index, sign in { 1, -1 } do
        local item = self:get(key .. "~e" .. index, "BoxHandleAdornment")
        if item then
            local side = Vector3.new(-front.Z, 0, front.X) * sign
            local middle = Vector3.new(center.X, top, center.Z) + side * ((inner + outer) / 2)
            put(item, "Size", Vector3.new(EDGE, THICK, length))
            put(item, "Color3", color)
            put(item, "Transparency", 1 - line)
            place(self, item, CFrame.lookAt(middle, middle + side))
        end
    end
end

function Floor.strip(self: any, key: string, near: { Vector3 }, far: { Vector3 }, color: Color3, alpha: number)
    local group = self.Groups[key]
    if group and group.Near == near and group.Far == far then
        for _, item in group.Items do
            item.Used = true
        end
        return
    end
    if group then
        for _, item in group.Items do
            item.Used = false
        end
    end
    local items: { Item } = {}
    for index = 1, math.min(#near, #far) - 1 do
        local a, b, c, d = near[index], near[index + 1], far[index], far[index + 1]
        local along = b - a
        if along.Magnitude > 0.001 then
            local item = self:get(key .. "#" .. index, "BoxHandleAdornment")
            if item then
                local middle = (a + b + c + d) / 4
                local width = ((c + d) / 2 - (a + b) / 2).Magnitude
                put(item, "Size", Vector3.new(math.max(width, 0.05), THICK, along.Magnitude + 0.06))
                put(item, "Color3", color)
                put(item, "Transparency", 1 - alpha)
                place(self, item, CFrame.lookAt(middle, middle + along))
                table.insert(items, item)
            end
        end
    end
    self.Groups[key] = { Near = near, Far = far, Items = items }
end

function Floor.clear(self: any)
    pcall(function()
        self.Folder:Destroy()
    end)
    table.clear(self.Items)
    table.clear(self.Groups)
    if Env.get(KEEP) == self.Folder then
        Env.set(KEEP, nil)
    end
end

return Floor
end
modules["glide"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local Glide = {}
Glide.__index = Glide

local ACTIONS: { [string]: string } = { Dribbling = "DribbleGlide", Gathering = "GatherGlide", Shooting = "ShotGlide" }

local LIMIT = 27
local HARD_CAP = 1.2
local PINNED_SPEED = 1.5
local PINNED_TIME = 0.15
local MIN_TIME = 0.35
local RUN_MEMORY = 0.3

function Glide.new(read: (string) -> any): any
    return setmetatable({ Read = read, Action = nil :: any, Direction = nil :: Vector3?, Speed = 0, Wrote = nil :: Vector3?, Done = false }, Glide)
end

local function serverVelocity(mine: any): Vector3
    local value = mine:GetAttribute("ServerVelocity")
    if typeof(value) == "Vector3" then
        return Vector3.new(value.X, 0, value.Z)
    end
    return Vector3.zero
end

function Glide.letGo(self: any, mine: any?, mover: any?)
    local wrote: Vector3? = self.Wrote
    self.Wrote = nil
    self.Seen = nil
    self.PinnedAt = nil
    if wrote and mover and not Court.HandsOff and not (mine and Court.held(mine)) then
        pcall(function()
            if (mover.Velocity - wrote).Magnitude < 0.05 then
                mover.Velocity = if mine then serverVelocity(mine) else Vector3.zero
            end
        end)
    end
end

function Glide.physics(self: any)
    local mine = Court.Mine
    local action = if mine then mine:GetAttribute("Action") else nil
    local flag = if type(action) == "string" then ACTIONS[action] else nil
    local part, mover = Court.proxy()
    local now = os.clock()
    if not flag and part then
        local velocity = part.AssemblyLinearVelocity
        local planar = Vector3.new(velocity.X, 0, velocity.Z)
        local slowed = self.RanAt ~= nil and now - self.RanAt < RUN_MEMORY and planar.Magnitude < self.RanSpeed
        if planar.Magnitude > 2 and not slowed then
            self.Ran, self.RanAt, self.RanSpeed = planar.Unit, now, planar.Magnitude
        end
    end
    if not mine or not flag or self.Read(flag) ~= true or mine:GetAttribute("CanMove") == true or mine:GetAttribute("Stunned") == true or Court.HandsOff or Court.Stopped then
        if self.Action ~= nil then
            self:letGo(mine, mover)
        end
        self.Action = nil
        self.Done = false
        return
    end
    if not part or not mover then
        return
    end
    local dt = math.min(now - (self.Last or now), 0.1)
    self.Last = now
    if self.Action ~= action then
        if self.Action ~= nil then
            self:letGo(mine, mover)
        end
        self.Action = action
        self.Since = now
        self.Done = false
        local velocity = part.AssemblyLinearVelocity
        local planar = Vector3.new(velocity.X, 0, velocity.Z)
        self.Speed = planar.Magnitude
        self.Entry = math.min(planar.Magnitude, LIMIT)
        self.Direction = if planar.Magnitude > 1 then planar.Unit else nil
        local recent = self.RanAt ~= nil and now - self.RanAt < 0.7
        if planar.Magnitude < 2 and recent then
            self.Speed = self.RanSpeed
            self.Entry = math.min(self.RanSpeed, LIMIT)
            self.Direction = self.Ran
        elseif action == "Dribbling" and recent and self.RanSpeed > planar.Magnitude then
            self.Speed = self.RanSpeed
            self.Entry = math.min(self.RanSpeed, LIMIT)
            self.Direction = self.Direction or self.Ran
        end
    end
    if self.Done then
        return
    end
    local elapsed = now - (self.Since or now)
    local length = math.max((tonumber(self.Read(flag .. "Time")) or 400) / 1000, MIN_TIME)
    if elapsed > math.min(length * 1.75, HARD_CAP) then
        self.Done = true
        self:letGo(mine, mover)
        return
    end
    local heading = Court.heading()
    local direction: Vector3? = heading or self.Direction
    if not direction then
        self:letGo(mine, mover)
        return
    end
    local limit: number = self.Read(flag .. "Speed") or 10
    if action == "Gathering" then
        local distance = Court.rimDistance(part.Position)
        if distance and distance < 13 then
            self.Done = true
            self:letGo(mine, mover)
            return
        end
    end
    if action == "Shooting" then
        limit = math.min(limit, 8)
        if elapsed > 0.3 then
            self.Done = true
            self:letGo(mine, mover)
            return
        end
    end
    if not heading then
        self.Speed = self.Speed * math.exp(-3 * dt)
    end
    local entry: number = self.Entry or limit
    local cap = limit + math.max(entry - limit, 0) * math.exp(-10 * elapsed)
    local speed: number = math.min(self.Speed, cap)
    if elapsed > length then
        speed *= math.clamp(1 - (elapsed - length) / (length * 0.75), 0, 1)
    end
    if speed < 2 then
        self:letGo(mine, mover)
        return
    end
    if action == "Shooting" then
        local distance, rim = Court.rimDistance(part.Position)
        if distance and rim and distance < 24 then
            local toRim = Vector3.new(rim.Position.X - part.Position.X, 0, rim.Position.Z - part.Position.Z)
            if distance < 4.5 or (toRim.Magnitude > 0.1 and toRim.Unit:Dot(direction) < 0.2) then
                self.Done = true
                self:letGo(mine, mover)
                return
            end
            speed = math.min(speed, distance * 2.5)
        end
    end
    local actual = part.AssemblyLinearVelocity
    if self.Wrote and Vector3.new(actual.X, 0, actual.Z).Magnitude < PINNED_SPEED and speed > 6 then
        self.PinnedAt = self.PinnedAt or now
        if now - self.PinnedAt > PINNED_TIME then
            self.Done = true
            self:letGo(mine, mover)
            return
        end
    else
        self.PinnedAt = nil
    end
    local strength = math.clamp((tonumber(self.Read(flag .. "Strength")) or 100) / 100, 0, 1)
    local blend = 0.5 + 0.5 * strength
    local game0 = mover.Velocity
    local dribble = action == "Dribbling"
    if self.Wrote and (game0 - self.Wrote).Magnitude < 0.05 then
        local server = mine:GetAttribute("ServerVelocity")
        game0 = if dribble and typeof(server) ~= "Vector3" then self.Wrote else serverVelocity(mine)
    else
        local seen: Vector3? = self.Seen
        local fresh = not (seen and (game0 - seen).Magnitude < 0.05)
        self.Seen = nil
        if dribble and fresh and Vector3.new(game0.X, 0, game0.Z).Magnitude >= math.min(speed, LIMIT) then
            self.Wrote = nil
            self.Seen = game0
            return
        end
    end
    local target = math.min(speed, LIMIT)
    local moving = Vector3.new(game0.X, 0, game0.Z)
    local wanted
    if dribble then
        local aimed = serverVelocity(mine)
        local along = if aimed.Magnitude > 0.5 then aimed.Unit elseif moving.Magnitude > PINNED_SPEED then moving.Unit else direction
        wanted = moving + along * math.max(0, target - math.max(moving:Dot(along), 0)) * blend
    else
        wanted = moving:Lerp(direction * target, blend)
    end
    local written = Vector3.new(wanted.X, game0.Y, wanted.Z)
    mover.Velocity = written
    self.Wrote = written
end

return Glide
end
modules["greennote"] = function(...)

local import: (string) -> any = ...
local Env: typeof(require("./env")) = import("env")

local GreenNote = {}

local POPUP = "autoGreenNote"
local FILE = "oklo scripts/practicalbasketball/green_note.json"
local WAIT = 7
local EDGE = 16
local TOP = 54
local LINE = 18
local SECTION = 14
local SWITCH = 32
local GAP = 8
local BUTTON = 28
local LINES = {
    "Auto Green works, if it does for you, adjust the release",
    "timing and experiment what would work best for you and",
    "your ping (eg. +15 release timing for 40-50ms and so on).",
    "Please do not report auto green as broken when it isn't.",
}

function GreenNote.attach(ui: any)
    local saved = Env.readJson(FILE)
    local hidden = type(saved) == "table" and saved.Hidden == true
    local was = false
    local pending = false
    local never = false
    local waited = 0
    local seen = 0

    ui:popup(POPUP, {
        Width = 440,
        Height = TOP + #LINES * LINE + SECTION + SWITCH + GAP + BUTTON + EDGE,
        Locked = true,
        Render = function(kit: any, window: any)
            local now = os.clock()
            waited += math.min(now - seen, 0.1)
            seen = now
            local pal = window.Pal
            local width = kit.Width - EDGE * 2
            kit:title("Auto Green")
            kit:lines(LINES, TOP + LINE / 2, LINE, 13)
            kit:switchRow("greennote:never", EDGE, TOP + #LINES * LINE + SECTION, width, SWITCH, "Don't show again", never, function()
                never = not never
            end)
            local left = math.ceil(WAIT - waited)
            local ready = left <= 0
            kit:button("greennote:close", EDGE, kit.Height - EDGE - BUTTON, width, BUTTON, function()
                if waited < WAIT then
                    return
                end
                if never then
                    hidden = true
                    Env.writeJson(FILE, { Hidden = true })
                end
                window:closePopup()
            end, {
                label = if ready then "Close" else "Close in " .. tostring(left) .. "s",
                disabled = not ready,
                textColor = if ready then pal.Text else pal.Disabled,
                base = if ready then nil else pal.Panel:Lerp(pal.Main, 0.6),
                hoverMix = if ready then 1 else 0,
            })
        end,
    })

    ui:onFrame(function(frame: any)
        local on = ui:get("AutoGreen") == true
        if on and not was and not hidden then
            pending = true
        end
        if not on then
            pending = false
        end
        was = on
        if not pending or not frame.Visible then
            return
        end
        local window = ui.Window
        local state = window.State
        if window.Welcome or window.Popup.Name ~= "None" or state.UpdateNoticePending or state.ThanksPending or state.KeybindPending then
            return
        end
        pending = false
        never = false
        waited = 0
        seen = os.clock()
        window:openPopup(POPUP)
    end)
end

return GreenNote
end
modules["greentune"] = function(...)

local Tune = {}
Tune.__index = Tune

type Map = { [string]: any }

local STEP = 0.004
local LOW = -0.25
local COUNT = 126
local HALF = 4
local BLUR = 0.007
local OUTLIER = 0.08
local TAIL = 0.08
local HYSTERESIS = 0.08
local GAIN = 1
local LONGEST = 0.15
local SURPRISE = 0.2
local STRIKES = 2
local SURGE = 40
local PROBE = 0.01
local PROBE_AFTER = 3
local HISTORY = 6

local PERFECT = 0.0165
local EARLY_GOOD = -0.045
local LATE_GOOD = 0.082
local EARLY_SLIGHT = -0.068
local EARLY_FAR = -0.135
local LATE_FAR = 0.2
local LATE_WORST = 0.3

local function logistic(z: number): number
    if z > 20 then
        return 1
    elseif z < -20 then
        return 0
    end
    return 1 / (1 + math.exp(-1.7 * z))
end

local function inside(x: number, low: number, high: number): number
    local above = if low == -math.huge then 1 else logistic((x - low) / BLUR)
    local below = if high == math.huge then 0 else logistic((x - high) / BLUR)
    return above - below
end

local function likelihood(class: number, x: number): number
    local share: number
    if class == 5 then
        share = inside(x, -PERFECT, PERFECT)
    elseif class == 4 then
        share = inside(x, EARLY_GOOD, -PERFECT) + inside(x, PERFECT, LATE_GOOD)
    elseif class == 3 then
        share = inside(x, EARLY_SLIGHT, EARLY_GOOD)
    elseif class == 2 then
        share = inside(x, EARLY_FAR, EARLY_SLIGHT)
    elseif class == 1 then
        share = inside(x, -math.huge, EARLY_FAR)
    elseif class == 6 then
        share = inside(x, LATE_GOOD, LATE_FAR)
    elseif class == 7 then
        share = inside(x, LATE_FAR, LATE_WORST)
    else
        share = inside(x, LATE_WORST, math.huge)
    end
    return (1 - OUTLIER) * share + OUTLIER / 8
end

Tune.likelihood = likelihood

local function binOf(lead: number): number
    return math.clamp(math.floor((lead - LOW) / STEP + 0.5) + 1, 1, COUNT)
end

local function leadOf(bin: number): number
    return LOW + (bin - 1) * STEP
end

local function bell(centre: number, sigma: number): { number }
    local list: { number } = table.create(COUNT, 0)
    local sum = 0
    for index = 1, COUNT do
        local z = (leadOf(index) - centre) / sigma
        local value = math.exp(-0.5 * z * z)
        list[index] = value
        sum += value
    end
    if sum <= 0 then
        for index = 1, COUNT do
            list[index] = 1 / COUNT
        end
        return list
    end
    for index = 1, COUNT do
        list[index] /= sum
    end
    return list
end

local function prior(centre: number, sigma: number): { number }
    local near = bell(centre, sigma)
    local far = bell(centre, 0.09)
    for index = 1, COUNT do
        near[index] = 0.88 * near[index] + 0.12 * far[index]
    end
    return near
end

local function blur(list: { number }, passes: number)
    for _ = 1, passes do
        local carry = list[1]
        for index = 1, COUNT do
            local here = list[index]
            local after = if index < COUNT then list[index + 1] else here
            list[index] = 0.25 * carry + 0.5 * here + 0.25 * after
            carry = here
        end
    end
end

function Tune.new(): any
    return setmetatable({ Kinds = {}, Recent = nil }, Tune)
end

function Tune.reset(self: any)
    table.clear(self.Kinds)
    self.Recent = nil
end

function Tune.state(self: any, kind: string, centre: number?): any
    local kinds: Map = self.Kinds
    local state = kinds[kind]
    if not state then
        local start = centre or self.Recent or 0
        state = { P = prior(start, if centre then 0.022 else 0.035), B = start, Ping = nil, N = 0, Strikes = 0, History = {} }
        kinds[kind] = state
    end
    return state
end

function Tune.forget(self: any, kind: string)
    self.Kinds[kind] = nil
end

function Tune.lead(self: any, kind: string): number?
    local state = self.Kinds[kind]
    return if state then state.B else nil
end

function Tune.observe(self: any, kind: string, class: number, applied: number, ping: number?, centre: number?): number
    local state = self:state(kind, centre)
    local list: { number } = state.P
    local passes = 1
    if ping and state.Ping then
        local moved = math.abs(ping - state.Ping)
        if moved > 0.02 then
            local sigma = 0.1 * moved
            passes += math.min(80, math.floor((sigma / STEP) ^ 2 * 2))
        end
    end
    if state.Strikes >= STRIKES then
        passes += SURGE
    end
    if ping then
        state.Ping = ping
    end
    blur(list, passes)
    local sum = 0
    for index = 1, COUNT do
        local value = (1 - TAIL) * list[index] + TAIL / COUNT
        value *= likelihood(class, leadOf(index) - applied)
        list[index] = value
        sum += value
    end
    state.Strikes = if sum < SURPRISE then state.Strikes + 1 else 0
    if sum < 1e-12 then
        state.P = prior(applied, 0.05)
        list = state.P
    else
        for index = 1, COUNT do
            list[index] /= sum
        end
    end
    local best, bestMass = 1, -1
    local mass: { number } = table.create(COUNT, 0)
    local running = 0
    local prefix: { number } = table.create(COUNT + 1, 0)
    for index = 1, COUNT do
        running += list[index]
        prefix[index + 1] = running
    end
    for index = 1, COUNT do
        local first = math.max(1, index - HALF)
        local last = math.min(COUNT, index + HALF)
        local value = prefix[last + 1] - prefix[first]
        mass[index] = value
        local nearer = math.abs(leadOf(index) - applied) < math.abs(leadOf(best) - applied)
        if value > bestMass + 1e-9 or (math.abs(value - bestMass) <= 1e-9 and nearer) then
            best = index
            bestMass = value
        end
    end
    local at = binOf(applied)
    local target = applied
    if mass[best] - mass[at] >= HYSTERESIS then
        local first = math.max(1, best - HALF)
        local last = math.min(COUNT, best + HALF)
        local total, weighted = 0, 0
        for index = first, last do
            total += list[index]
            weighted += list[index] * leadOf(index)
        end
        target = if total > 0 then weighted / total else leadOf(best)
    end
    local current: number = state.B
    local history: { number } = state.History
    table.insert(history, class)
    if #history > HISTORY then
        table.remove(history, 1)
    end
    if target == applied then
        local goods = 0
        for _, past in history do
            if past == 4 then
                goods += 1
            end
        end
        if goods >= PROBE_AFTER then
            local early, late = 0, 0
            for index = 1, COUNT do
                if leadOf(index) < applied then
                    early += list[index]
                else
                    late += list[index]
                end
            end
            target = applied + (if late >= early then PROBE else -PROBE)
            table.clear(history)
        end
    else
        table.clear(history)
    end
    local step = math.clamp(GAIN * (target - current), -LONGEST, LONGEST)
    local limit = leadOf(COUNT) - STEP
    local nextLead = math.clamp(current + step, LOW + STEP, limit)
    state.B = nextLead
    state.N += 1
    self.Recent = nextLead
    return nextLead
end

return Tune
end
modules["hidename"] = function(...)

local HideName = {}
HideName.__index = HideName

local players: any = game:GetService("Players")
local textService: any = game:GetService("TextService")
local assetService: any = game:GetService("AssetService")

local MIN_TOKEN = 3
local REFRESH_EVERY = 1.5
local WIDE = 100000
local REF = 100
local ASCENT = 0.19
local CAP = 0.21
local XHEIGHT = 0.345
local BASE = 0.79
local DESCENT = 0.955
local SHEAR = 0.2
local SIGMA = 0.26
local TEXEL = 24
local PEAK = 0.82
local CURVE = 0.85
local OVERLAY = "OkloBlur"
local SMEAR = "OkloSmear"
local SAMPLES = 20
local GOLDEN = 2.39996323
local DRIFT = 0.02
local MEASURE_CAP = 4000

local ENTITIES: { [string]: string } = { lt = "<", gt = ">", amp = "&", quot = "\"", apos = "'" }

local SHAPES: { [string]: string } = {
    a = "x-x111", b = "a-x110", c = "x--110", d = "x-a110", e = "x-x111", f = "-a-100", g = "x-d110",
    h = "a-x100", k = "a-x001", l = "-a-000", m = "xxx100", n = "x-x100", o = "x-x110", p = "d-x110",
    q = "x-d110", r = "x--100", s = "---111", t = "-t-110", u = "x-x010", v = "x-x010", w = "xxx010",
    x = "x-x001", y = "x-d010", z = "---111",
    I = "-c-000", J = "--c010", L = "c--010", T = "-c-100", V = "c-c010", Y = "-c-100", M = "ccc000",
    W = "ccc010", O = "c-c110", ["1"] = "-c-000", ["7"] = "--c100",
}

local function escape(text: string): string
    text = string.gsub(text, "&", "&amp;")
    text = string.gsub(text, "<", "&lt;")
    text = string.gsub(text, ">", "&gt;")
    text = string.gsub(text, "\"", "&quot;")
    text = string.gsub(text, "'", "&apos;")
    return text
end

local function plainOf(text: string, rich: boolean): (string, { number })
    local map: { number } = {}
    if not rich then
        for index = 1, #text + 1 do
            map[index] = index
        end
        return text, map
    end
    local out: { string } = {}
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
                for index = at + 1, (stop :: number) - 1 do
                    map[index] = size
                end
                at = stop :: number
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

local function mask(text: string, tokens: { string }, custom: string, remove: boolean, rich: boolean): (string, boolean, boolean, { { number } })
    local lowered = string.lower(text)
    local soft = custom == "" and not remove
    local parts: { string } = {}
    local spans: { { number } } = {}
    local at = 1
    local changed = false
    local function plain(piece: string): string
        if soft and not rich then
            return escape(piece)
        end
        return piece
    end
    while at <= #text do
        local first: number? = nil
        local last: number = 0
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

function HideName.new(read: (string) -> any, notify: ((boolean, string?) -> ())?): any
    return setmetatable({
        Read = read,
        Notify = notify,
        On = false,
        Everyone = false,
        Remove = false,
        Custom = "",
        Signature = "",
        CheckedAt = 0,
        Tokens = {} :: { string },
        Originals = setmetatable({}, { __mode = "k" }) :: any,
        Masked = setmetatable({}, { __mode = "k" }) :: any,
        Flipped = setmetatable({}, { __mode = "k" }) :: any,
        Links = setmetatable({}, { __mode = "k" }) :: any,
        States = setmetatable({}, { __mode = "k" }) :: any,
        Bakes = {} :: any,
        Measures = {} :: any,
        MeasureCount = 0,
        Roots = {} :: { any },
        Editable = nil :: boolean?,
    }, HideName)
end

local function textual(item: any): boolean
    if item.Name == SMEAR then
        return false
    end
    return item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox")
end

local function gather(everyone: boolean): ({ string }, string)
    local seen: { [string]: boolean } = {}
    local tokens: { string } = {}
    local function add(value: any)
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

local function characters(text: string): { string }
    local list: { string } = {}
    local ok = pcall(function()
        for _, code in utf8.codes(text) do
            list[#list + 1] = utf8.char(code)
        end
    end)
    if not ok then
        table.clear(list)
        for index = 1, #text do
            list[index] = string.sub(text, index, index)
        end
    end
    return list
end

local function starts(text: string): { number }
    local list: { number } = {}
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

local function shapes(chars: { string }, edges: { number }, stroke: number): { { number } }
    local rects: { { number } } = {}
    local function add(l: number, t: number, r: number, b: number)
        if r > l and b > t then
            rects[#rects + 1] = { l, t, r, b }
        end
    end
    for index, char in chars do
        local x0, x1 = edges[index], edges[index + 1]
        local inset = math.min(0.07, (x1 - x0) * 0.14)
        local left, right = x0 + inset, x1 - inset
        local sw = math.min(stroke, (right - left) * 0.42)
        local bar = sw * 0.85
        local middle = (left + right) / 2
        if char == " " or char == "\t" or char == "\u{A0}" then
            continue
        elseif char == "'" or char == "’" or char == "`" then
            add(middle - sw / 2, ASCENT, middle + sw / 2, ASCENT + 0.2)
        elseif char == "\"" then
            add(left, ASCENT, left + sw, ASCENT + 0.2)
            add(right - sw, ASCENT, right, ASCENT + 0.2)
        elseif char == "." then
            add(middle - sw * 0.6, BASE - sw * 1.2, middle + sw * 0.6, BASE)
        elseif char == "," then
            add(middle - sw * 0.6, BASE - sw * 1.2, middle + sw * 0.6, BASE + 0.1)
        elseif char == ":" or char == ";" then
            add(middle - sw * 0.6, XHEIGHT, middle + sw * 0.6, XHEIGHT + sw * 1.2)
            add(middle - sw * 0.6, BASE - sw * 1.2, middle + sw * 0.6, BASE + (if char == ";" then 0.1 else 0))
        elseif char == "-" or char == "~" or char == "=" or char == "+" then
            local centre = (XHEIGHT + BASE) / 2
            add(left, centre - bar / 2, right, centre + bar / 2)
        elseif char == "_" then
            add(x0, DESCENT - bar, x1, DESCENT)
        elseif char == "i" or char == "j" then
            add(middle - sw / 2, ASCENT + 0.02, middle + sw / 2, ASCENT + 0.02 + sw)
            add(middle - sw / 2, XHEIGHT, middle + sw / 2, if char == "j" then DESCENT else BASE)
        else
            local code = SHAPES[char]
            if not code then
                local upper = string.upper(char) == char and string.lower(char) ~= char
                local digit = string.find(char, "^%d$") ~= nil
                code = if upper or digit then "c-c111" else "x-x110"
            end
            local tall = string.find(code, "c", 1, true) ~= nil
            local top = if tall then CAP else XHEIGHT
            local function stem(kind: string, l: number)
                if kind == "x" then
                    add(l, XHEIGHT, l + sw, BASE)
                elseif kind == "a" then
                    add(l, ASCENT, l + sw, BASE)
                elseif kind == "d" then
                    add(l, XHEIGHT, l + sw, DESCENT)
                elseif kind == "c" then
                    add(l, CAP, l + sw, BASE)
                elseif kind == "t" then
                    add(l, 0.27, l + sw, BASE)
                end
            end
            stem(string.sub(code, 1, 1), left)
            stem(string.sub(code, 2, 2), middle - sw / 2)
            stem(string.sub(code, 3, 3), right - sw)
            if string.sub(code, 4, 4) == "1" then
                add(left, top, right, top + bar)
            end
            if string.sub(code, 5, 5) == "1" then
                add(left, BASE - bar, right, BASE)
            end
            if string.sub(code, 6, 6) == "1" then
                local centre = (top + BASE) / 2
                add(left, centre - bar / 2, right, centre + bar / 2)
            end
        end
    end
    return rects
end

local function bake(chars: { string }, edges: { number }, stroke: number, italic: boolean): (buffer, number, number, number, number)
    local pad = SIGMA * 3
    local leftLean = if italic then SHEAR * math.max(0, DESCENT + pad - BASE + 0.25) else 0
    local rightLean = if italic then SHEAR * math.max(0, BASE - (ASCENT - pad) - 0.25) else 0
    local span = edges[#edges] - edges[1]
    local originX = edges[1] - pad - leftLean
    local originY = ASCENT - pad
    local width = math.max(1, math.ceil((span + pad * 2 + leftLean + rightLean) * TEXEL))
    local height = math.max(1, math.ceil((DESCENT - ASCENT + pad * 2) * TEXEL))
    local total = width * height
    local ink: { number } = table.create(total, 0)
    for _, rect in shapes(chars, edges, stroke) do
        local top = (rect[2] - originY) * TEXEL
        local bottom = (rect[4] - originY) * TEXEL
        for row = math.max(0, math.floor(top)), math.min(height - 1, math.ceil(bottom) - 1) do
            local cover = math.min(bottom, row + 1) - math.max(top, row)
            if cover > 0 then
                local shift = 0
                if italic then
                    shift = SHEAR * (BASE - (originY + (row + 0.5) / TEXEL) - 0.25)
                end
                local l = (rect[1] + shift - originX) * TEXEL
                local r = (rect[3] + shift - originX) * TEXEL
                for col = math.max(0, math.floor(l)), math.min(width - 1, math.ceil(r) - 1) do
                    local across = math.min(r, col + 1) - math.max(l, col)
                    if across > 0 then
                        local at = row * width + col + 1
                        ink[at] = math.min(1, ink[at] + across * cover)
                    end
                end
            end
        end
    end
    local deviation = SIGMA * TEXEL
    local radius = math.ceil(deviation * 3)
    local kernel: { number } = {}
    local sum = 0
    for offset = -radius, radius do
        local weight = math.exp(-(offset * offset) / (2 * deviation * deviation))
        kernel[offset + radius + 1] = weight
        sum += weight
    end
    for index, weight in kernel do
        kernel[index] = weight / sum
    end
    local pass: { number } = table.create(total, 0)
    for row = 0, height - 1 do
        local base = row * width
        for col = 0, width - 1 do
            local value = 0
            for offset = math.max(-radius, -col), math.min(radius, width - 1 - col) do
                value += ink[base + col + offset + 1] * kernel[offset + radius + 1]
            end
            pass[base + col + 1] = value
        end
    end
    local peak = 0
    for row = 0, height - 1 do
        for col = 0, width - 1 do
            local value = 0
            for offset = math.max(-radius, -row), math.min(radius, height - 1 - row) do
                value += pass[(row + offset) * width + col + 1] * kernel[offset + radius + 1]
            end
            ink[row * width + col + 1] = value
            if value > peak then
                peak = value
            end
        end
    end
    local pixels = buffer.create(total * 4)
    buffer.fill(pixels, 0, 255)
    for index = 1, total do
        local alpha = if peak > 0 then PEAK * (ink[index] / peak) ^ CURVE else 0
        buffer.writeu8(pixels, (index - 1) * 4 + 3, math.clamp(math.floor(alpha * 255 + 0.5), 0, 255))
    end
    return pixels, width, height, originX, originY
end

local function strokeOf(face: any): number
    local weight = 400
    pcall(function()
        weight = face.Weight.Value
    end)
    return 0.075 + (math.clamp(weight, 100, 900) - 100) / 800 * 0.07
end

local function italicOf(item: any): boolean
    local ok, italic = pcall(function()
        return item.FontFace.Style == Enum.FontStyle.Italic
    end)
    return ok and italic == true
end
local function padding(item: any, box: Vector2): (number, number, number, number)
    local pad: any = item:FindFirstChildOfClass("UIPadding")
    if not pad then
        return 0, 0, 0, 0
    end
    return pad.PaddingLeft.Scale * box.X + pad.PaddingLeft.Offset,
        pad.PaddingTop.Scale * box.Y + pad.PaddingTop.Offset,
        pad.PaddingRight.Scale * box.X + pad.PaddingRight.Offset,
        pad.PaddingBottom.Scale * box.Y + pad.PaddingBottom.Offset
end

local function wrapLine(widths: { [number]: number }, text: string, limit: number): { { number } }
    local rows: { { number } } = {}
    local from = 1
    local fallback: number? = nil
    local stops: { number } = {}
    for position in string.gmatch(text, "() ") do
        stops[#stops + 1] = position :: any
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

function HideName.layout(self: any, item: any, state: any): boolean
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
    local rows: { { number } } = {}
    local function build(size: number): number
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

local function proportional(item: any, state: any): (number?, number?)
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

local function fontKey(face: any, italic: boolean): string
    local key = "?"
    pcall(function()
        key = face.Family .. "|" .. face.Weight.Name .. "|" .. face.Style.Name
    end)
    return key .. "|" .. tostring(italic)
end

function HideName.texture(self: any, item: any, state: any, piece: any): any
    local cached = state.Textures[piece.Key]
    if cached ~= nil then
        return cached
    end
    local result: any = false
    if self.Editable ~= false then
        local key = state.Font .. "|" .. piece.Text
        local shared = self.Bakes[key]
        if shared then
            result = shared
        else
            local ok, made = pcall(function()
                local widths = state.Widths[piece.Line]
                local chars = characters(piece.Text)
                local positions = starts(piece.Text)
                local edges: { number } = {}
                for index, position in positions do
                    local at = widths[piece.From + position - 1]
                    edges[index] = ((at or widths[piece.From]) - widths[piece.From]) / REF
                end
                edges[#positions + 1] = (widths[piece.To + 1] - widths[piece.From]) / REF
                local pixels, width, height, originX, originY = bake(chars, edges, strokeOf(item.FontFace), state.Italic)
                local image = assetService:CreateEditableImage({ Size = Vector2.new(width, height) })
                image:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), pixels)
                return {
                    Image = image,
                    Content = Content.fromObject(image),
                    X = originX,
                    Y = originY,
                    W = width / TEXEL,
                    H = height / TEXEL,
                }
            end)
            if ok and made then
                self.Editable = true
                self.Bakes[key] = made
                result = made
            else
                self.Editable = false
            end
        end
    end
    state.Textures[piece.Key] = result
    return result
end

local function smear(piece: any): any
    local frame = Instance.new("Frame")
    frame.Name = OVERLAY
    frame.BorderSizePixel = 0
    frame.BackgroundTransparency = 1
    frame.ClipsDescendants = false
    pcall(function()
        frame.Active = false
        frame.Interactable = false
    end)
    for index = 1, SAMPLES do
        local across = math.sqrt(index / SAMPLES)
        local label = Instance.new("TextLabel")
        label.Name = SMEAR
        label.BackgroundTransparency = 1
        label.BorderSizePixel = 0
        label.RichText = false
        label.Text = piece.Text
        label.TextStrokeTransparency = 1
        label.TextWrapped = false
        label.TextScaled = false
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextYAlignment = Enum.TextYAlignment.Top
        label.Size = UDim2.fromScale(1, 1)
        label:SetAttribute("Across", across)
        label:SetAttribute("Angle", index * GOLDEN)
        label:SetAttribute("Alpha", 0.15 * (1 - across * 0.7))
        pcall(function()
            label.Active = false
            label.Interactable = false
        end)
        label.Parent = frame
    end
    return frame
end
local function hostOf(item: any): any
    local root: any = item:FindFirstAncestorWhichIsA("LayerCollector")
    local highest: any = nil
    local node: any = item
    while node and node ~= root do
        if node:IsA("GuiObject") and node.AutomaticSize ~= Enum.AutomaticSize.None then
            highest = node
        end
        node = node.Parent
    end
    local host: any = if highest then highest.Parent else item
    while host and host ~= root and (not host:IsA("GuiObject") or host:FindFirstChildWhichIsA("UIGridStyleLayout") ~= nil) do
        host = host.Parent
    end
    return host or root
end

local function scaleOf(host: any): number
    local scale = 1
    local node: any = host
    while node and not node:IsA("LayerCollector") do
        local found: any = node:FindFirstChildWhichIsA("UIScale")
        if found and found.Scale > 0 then
            scale *= found.Scale
        end
        node = node.Parent
    end
    return scale
end

function HideName.sync(self: any, item: any, state: any)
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
    local function part(rest: number, span: number): number
        return if span > 0 then rest / span else 0
    end
    holder.Position = UDim2.new(part(x - wx, area.X), wx, part(y - wy, area.Y), wy)
    holder.Size = UDim2.new(part(w - ww, area.X), ww, part(h - wh, area.Y), wh)
    local visible = true
    local node: any = item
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

function HideName.holder(self: any, item: any, state: any): any
    local host = state.Host or item
    local holder = state.Holder
    if holder and holder.Parent == host then
        return holder
    end
    holder = Instance.new("Frame")
    holder.Name = OVERLAY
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

function HideName.style(self: any, item: any, state: any)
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
            for _, label in overlay:GetChildren() do
                if label:IsA("TextLabel") then
                    label.TextColor3 = color
                    label.TextTransparency = 1 - (label:GetAttribute("Alpha") or 0.1) * (1 - fade)
                end
            end
        end
    end
end

function HideName.place(self: any, item: any, state: any)
    if state.Dead then
        return
    end
    local rx = proportional(item, state)
    if rx and not state.Smeared and next(state.Overlays) ~= nil then
        if state.Host ~= item then
            self:sync(item, state)
        end
        return
    end
    self:layout(item, state)
    local bx, by = state.BoxX, state.BoxY
    local used: { [any]: boolean } = {}
    if bx > 0 and by > 0 then
        for _, piece in state.Pieces do
            local overlay = state.Overlays[piece.Key]
            local texture = self:texture(item, state, piece)
            if not overlay then
                if texture then
                    overlay = Instance.new("ImageLabel")
                    overlay.Name = OVERLAY
                    overlay.BackgroundTransparency = 1
                    overlay.BorderSizePixel = 0
                    overlay.ScaleType = Enum.ScaleType.Stretch
                    overlay.ImageContent = texture.Content
                    pcall(function()
                        overlay.Active = false
                        overlay.Interactable = false
                    end)
                else
                    overlay = smear(piece)
                    state.Smeared = true
                end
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
            if texture then
                local x = piece.X + texture.X * piece.F
                local y = piece.Y + texture.Y * piece.S
                overlay.Position = UDim2.fromScale(x / bx, y / by)
                overlay.Size = UDim2.fromScale(texture.W * piece.F / bx, texture.H * piece.S / by)
            else
                local reach = piece.S * SIGMA * 1.2
                overlay.Position = UDim2.fromScale(piece.X / bx, piece.Y / by)
                overlay.Size = UDim2.fromScale(piece.W / bx, piece.S / by)
                local size = math.max(1, math.floor(piece.S + 0.5))
                for _, label in overlay:GetChildren() do
                    if label:IsA("TextLabel") then
                        local across = label:GetAttribute("Across") or 0
                        local angle = label:GetAttribute("Angle") or 0
                        label.FontFace = item.FontFace
                        label.TextSize = size
                        label.Position = UDim2.fromOffset(math.cos(angle) * across * reach, math.sin(angle) * across * reach * 0.6)
                    end
                end
            end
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

function HideName.attach(self: any, item: any, state: any)
    state.Italic = italicOf(item)
    state.Font = fontKey(item.FontFace, state.Italic)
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
    local host = hostOf(item)
    state.Host = host
    state.HostScale = scaleOf(host)
    local root: any = item:FindFirstAncestorWhichIsA("LayerCollector")
    local node: any = item.Parent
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
        local walk: any = item
        while walk and walk ~= host do
            if walk:IsA("GuiObject") then
                links[#links + 1] = walk:GetPropertyChangedSignal("Visible"):Connect(follow)
            end
            walk = walk.Parent
        end
    end
    self:place(item, state)
end

function HideName.release(self: any, item: any)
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
    table.clear(state.Textures)
end

function HideName.track(self: any, item: any, text: string, spans: { { number } }, rich: boolean)
    self:release(item)
    local plain, map = plainOf(text, rich)
    local lines: { string } = {}
    local offsets: { number } = {}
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
    local parts: { any } = {}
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
        Textures = {},
        Clips = {},
        Dead = false,
        Valid = false,
        Italic = false,
        Smeared = false,
        Font = "",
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
            local prefix = fontKey(face, false) .. "|"
            local params: any = nil
            local function size(value: string): number
                local key = prefix .. value
                local known = measures[key]
                if known then
                    return known
                end
                if not params then
                    params = Instance.new("GetTextBoundsParams")
                    params.Font = face
                    params.Size = REF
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
                local want: { [number]: boolean } = { [1] = true, [#line + 1] = true }
                for _, part in parts do
                    if part.Line == index then
                        for _, position in starts(string.sub(line, part.From, part.To)) do
                            want[part.From + position - 1] = true
                        end
                        want[part.To + 1] = true
                    end
                end
                if wrapped then
                    for position in string.gmatch(line, "() ") do
                        want[position :: any] = true
                        want[(position :: any) + 1] = true
                    end
                end
                local widths: { [number]: number } = {}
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

function HideName.unflip(self: any, item: any)
    local before = self.Flipped[item]
    if before ~= nil then
        self.Flipped[item] = nil
        pcall(function()
            item.RichText = before
        end)
    end
end

function HideName.refresh(self: any, item: any, force: boolean?)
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
    local masked, changed, needsRich, spans = mask(current, self.Tokens, self.Custom, self.Remove, rich)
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

function HideName.watch(self: any, item: any)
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

function HideName.cover(self: any, root: any)
    if not root then
        return
    end
    local ok, list = pcall(function()
        return root:GetDescendants()
    end)
    if ok then
        for _, item in list do
            if textual(item) then
                self:watch(item)
            end
        end
    end
    local link = root.DescendantAdded:Connect(function(item: any)
        if self.On and textual(item) then
            self:watch(item)
        end
    end)
    self.Roots[#self.Roots + 1] = link
end

function HideName.enable(self: any)
    if not players.LocalPlayer then
        return
    end
    local tokens, signature = gather(self.Everyone)
    self.Tokens = tokens
    self.Signature = signature
    self.On = true
    if self.Notify then
        local ui: string? = nil
        if self.Custom ~= "" then
            ui = self.Custom
        elseif self.Remove then
            ui = ""
        end
        pcall(self.Notify, true, ui)
    end
    pcall(function()
        self:cover(players.LocalPlayer:FindFirstChildOfClass("PlayerGui"))
    end)
    pcall(function()
        self:cover(game:GetService("CoreGui"))
    end)
    pcall(function()
        self:cover(workspace)
    end)
end

function HideName.disable(self: any)
    self.On = false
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
    for _, made in self.Bakes do
        pcall(made.Image.Destroy, made.Image)
    end
    table.clear(self.Bakes)
    table.clear(self.Measures)
    self.MeasureCount = 0
    if self.Notify then
        pcall(self.Notify, false, nil)
    end
end

function HideName.step(self: any, now: number)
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
    if want ~= self.On then
        self.Everyone, self.Remove, self.Custom = everyone, remove, custom
        if want then
            self:enable()
        else
            self:disable()
        end
        return
    end
    if everyone ~= self.Everyone or remove ~= self.Remove or custom ~= self.Custom then
        self:disable()
        self.Everyone, self.Remove, self.Custom = everyone, remove, custom
        self:enable()
        return
    end
    if everyone and now - self.CheckedAt >= REFRESH_EVERY then
        self.CheckedAt = now
        local tokens, signature = gather(true)
        if signature ~= self.Signature then
            self.Tokens = tokens
            self.Signature = signature
            for item in self.Links do
                self:refresh(item, true)
            end
        end
    end
end

function HideName.shutdown(self: any)
    if self.On then
        self:disable()
    end
end

return HideName
end
modules["hook"] = function(...)

local import: (string) -> any = ...
local Env: typeof(require("./env")) = import("env")
local Court: typeof(require("./court")) = import("court")
local Aero: typeof(require("./aero")) = import("aero")

local Hook = {}

type Map = { [string]: any }

local NAME = "__PBShootHook"
local VERSION = 6

local CAPTURE = { Sprint = true, Steal = true, Pass = true, Dribble = true, Jump = true, Clutch = true, HoldG = true }

local getMethod: any = Env.getnamecallmethod
local ours: any = Env.checkcaller
local stopped = false

local function isPress(args: any): boolean
    for index = 1, args.n do
        local value = args[index]
        if type(value) == "boolean" then
            return value
        end
        if type(value) == "table" then
            for _, inner in value do
                if type(inner) == "boolean" then
                    return inner
                end
            end
        end
    end
    return true
end

local function dribbleKey(args: any): string
    for index = 1, args.n do
        local value = args[index]
        if type(value) == "string" then
            return value
        end
        if type(value) == "table" then
            for _, inner in value do
                if type(inner) == "string" then
                    return inner
                end
            end
        end
    end
    return "any"
end

local function capture(state: Map, name: string, args: any)
    local press = isPress(args)
    state.Calls[name] = args
    if press then
        state.Press[name] = args
    end
    if name == "Dribble" then
        local key = dribbleKey(args)
        if press or not state.Dribbles[key] then
            state.Dribbles[key] = args
        end
    end
    if name == "Sprint" and press then
        task.wait(0.25)
        local mine = Court.mine()
        if mine ~= nil and mine:GetAttribute("Sprinting") == true then
            state.SprintOn = args
        end
    end
end

local function watch(state: Map, remote: any, ...: any): boolean
    if not getMethod or getMethod() ~= "FireServer" or typeof(remote) ~= "Instance" then
        return false
    end
    if Court.Sending > 0 or (ours and ours()) then
        return false
    end
    local parent = remote.Parent
    if not parent or parent.Name ~= "InputService" then
        return false
    end
    local name = remote.Name
    if CAPTURE[name] then
        local blocker = state.Owner
        if name == "Pass" and type(blocker) == "table" and type(blocker.BlockPass) == "function" and blocker.BlockPass() == true then
            return true
        end
        local args = table.pack(...)
        local queue = state.Queue
        if #queue < 32 then
            queue[#queue + 1] = { name, args }
        end
        local owner = state.Owner
        if name == "Dribble" and type(owner) == "table" and type(owner.BlockDribble) == "function" then
            return owner.BlockDribble(args) == true
        end
        return false
    end
    if name ~= "Shoot" then
        return false
    end
    local owner = state.Owner
    if type(owner) ~= "table" then
        return false
    end
    local data = ...
    if type(data) ~= "table" then
        return false
    end
    local flag = rawget(data, "Shoot")
    if flag == true then
        owner.pressed(owner)
        owner.KeyDown = true
        owner.Swallow = false
        owner.ServerDown = true
        owner.PressPending = true
        owner.DunkPress = rawget(data, "UseSpace") == true
        return false
    end
    if flag ~= false then
        return false
    end
    owner.KeyDown = false
    if rawget(data, "Input") ~= nil then
        owner.ServerDown = false
        return false
    end
    if owner.Swallow == true then
        owner.Swallow = false
        return true
    end
    if owner.fakes(owner) then
        owner.fake(owner)
        return false
    end
    if owner.holding(owner) then
        if owner.Held == nil then
            owner.Held = os.clock()
        end
        return true
    end
    owner.ServerDown = false
    owner.passed(owner)
    return false
end

local function wrapped(state: Map, name: string, ...: any): boolean
    if CAPTURE[name] then
        local owner = state.Owner
        if name == "Pass" and type(owner) == "table" and type(owner.BlockPass) == "function" and owner.BlockPass() == true then
            return true
        end
        local args = table.pack(...)
        task.spawn(capture, state, name, args)
        if name == "Dribble" and type(owner) == "table" then
            if type(owner.BlockDribble) == "function" and owner.BlockDribble(args) == true then
                return true
            end
            if type(owner.onDribble) == "function" then
                pcall(owner.onDribble, owner)
            end
        end
        return false
    end
    if name ~= "Shoot" then
        return false
    end
    local owner = state.Owner
    if type(owner) ~= "table" or type(owner.shootCall) ~= "function" then
        return false
    end
    return owner:shootCall((...)) == true
end

local function rawNamecall(): any
    local getMeta = Env.getrawmetatable
    if not getMeta then
        return nil
    end
    local ok, meta = pcall(getMeta, game)
    if ok and type(meta) == "table" then
        return rawget(meta, "__namecall")
    end
    return nil
end

local function writeNamecall(target: any): boolean
    local getMeta = Env.getrawmetatable
    if not getMeta or type(target) ~= "function" then
        return false
    end
    return (pcall(function()
        local meta = getMeta(game)
        local lock = Env.setreadonly
        if lock then
            lock(meta, false)
        end
        rawset(meta, "__namecall", target)
        if lock then
            lock(meta, true)
        end
    end))
end

local function probe(): boolean
    local folder = Instance.new("Folder")
    folder.Name = "probe"
    local found = folder:FindFirstChild("none")
    local isFolder = folder:IsA("Folder")
    local isPart = folder:IsA("BasePart")
    local service = game:GetService("Players")
    local children = workspace:GetChildren()
    folder:Destroy()
    return found == nil and isFolder == true and isPart == false and typeof(service) == "Instance" and type(children) == "table"
end

local function live(state: Map): (boolean, boolean)
    local seen = false
    local before, off = state.Watch, state.Off
    state.Watch = function(): boolean
        seen = true
        return false
    end
    state.Off = nil
    local ok, works = pcall(probe)
    state.Watch = before
    state.Off = off
    return seen, ok and works == true
end

local function putBack(state: Map)
    local target: any = state.Clean or state.Original
    if type(target) ~= "function" then
        return
    end
    local hookMeta = Env.hookmetamethod
    if hookMeta then
        pcall(hookMeta, game, "__namecall", target)
    end
    local current = rawNamecall()
    if current ~= nil and current == state.Wrapped then
        writeNamecall(target)
    end
end

function Hook.install(): (any?, string?)
    local existing = Env.get(NAME)
    if type(existing) == "table" and existing.Mode == "wrap" then
        existing.Owner = nil
        Env.set(NAME, nil)
        existing = nil
    end
    if type(existing) == "table" then
        if existing.Version ~= VERSION or existing.Broken then
            existing.Owner = nil
            return nil, if existing.Broken then "broken" else "old"
        end
        local _, answers = live(existing)
        if answers then
            existing.Claim = Hook
            existing.Watch = watch
            existing.Off = nil
            return existing, nil
        end
        existing.Off = true
        existing.Owner = nil
        Env.set(NAME, nil)
    end
    local hookMeta = Env.hookmetamethod
    local original: any = rawNamecall()
    if not getMethod or (not hookMeta and (type(original) ~= "function" or not Env.setreadonly)) then
        return nil, "unsupported"
    end
    local clean: any = original
    if type(original) == "function" and Env.clonefunction then
        local cloned, copy = pcall(Env.clonefunction, original)
        if cloned and type(copy) == "function" then
            clean = copy
        end
    end
    local state: Map = {
        Owner = nil,
        Version = VERSION,
        Watch = watch,
        SprintOn = nil,
        Calls = {},
        Queue = {},
        Press = {},
        Dribbles = {},
        Original = original,
        Clean = clean,
        Claim = Hook,
    }
    local old: any = clean
    local function body(self: any, ...: any): ...any
        if not state.Off and getMethod and getMethod() == "FireServer" then
            local ok, hold = pcall(state.Watch, state, self, ...)
            if ok and hold == true then
                return
            end
        end
        return (old or clean)(self, ...)
    end
    if stopped then
        return nil, "stopped"
    end
    local why = "unsupported"
    local wrappers: { any } = {}
    if Env.newcclosure then
        table.insert(wrappers, Env.newcclosure)
    end
    table.insert(wrappers, false)
    Env.set(NAME, state)
    for _, wrap in wrappers do
        local wrapped: any = body
        if wrap then
            local made, closure = pcall(wrap, body)
            wrapped = if made and type(closure) == "function" then closure else nil
        end
        if wrapped then
            state.Wrapped = wrapped
            state.Off = nil
            old = clean
            local placed = false
            if hookMeta then
                local hookedOk, hooked = pcall(hookMeta, game, "__namecall", wrapped)
                placed = hookedOk
                if hookedOk and type(hooked) == "function" and hooked ~= wrapped then
                    old = hooked
                    if type(state.Clean) ~= "function" then
                        state.Clean = hooked
                        clean = hooked
                    end
                end
            elseif type(clean) == "function" then
                placed = writeNamecall(wrapped)
            end
            local seen, works = live(state)
            local fine = placed and works
            if stopped then
                state.Off = true
                old = clean
                putBack(state)
                if live(state) then
                    state.Broken = true
                else
                    Env.set(NAME, nil)
                end
                return nil, "stopped"
            end
            if fine then
                return state, nil
            end
            why = "broken"
            state.Off = true
            old = clean
            if seen or not works then
                putBack(state)
                if live(state) then
                    state.Broken = true
                    state.Owner = nil
                    return nil, "broken"
                end
            end
        end
    end
    Env.set(NAME, nil)
    return nil, why
end

function Hook.drain()
    local state = Env.get(NAME)
    if type(state) ~= "table" or state.Claim ~= Hook then
        return
    end
    local queue = state.Queue
    if type(queue) ~= "table" or #queue == 0 then
        return
    end
    state.Queue = {}
    for _, item in queue do
        task.spawn(capture, state, item[1], item[2])
    end
end

local function bindWrap(owner: any, light: boolean?): boolean
    local existing = Env.get(NAME)
    local state: Map = if type(existing) == "table" and existing.Mode == "wrap" and existing.Version == VERSION
        then existing
        else { Version = VERSION, Mode = "wrap", SprintOn = nil, Calls = {}, Queue = {}, Press = {}, Dribbles = {} }
    if type(existing) == "table" and existing ~= state then
        existing.Owner = nil
    end
    local installed = Aero.install(function(name: string, ...: any): boolean
        return wrapped(state, name, ...)
    end, light)
    if not installed then
        return false
    end
    state.Claim = Hook
    state.Off = nil
    state.Owner = owner
    Env.set(NAME, state)
    return true
end

function Hook.bind(owner: any, allowHook: boolean?, light: boolean?): (boolean, string?)
    local done, wrappedOk = pcall(bindWrap, owner, light)
    if done and wrappedOk then
        return true, "wrap"
    end
    if allowHook == false then
        return false, "safe"
    end
    local ok, state, why = pcall(Hook.install)
    if ok and type(state) == "table" then
        state.Owner = owner
        return true, "hook"
    end
    return false, if ok then why else "broken"
end

function Hook.owned(owner: any): boolean
    local state = Env.get(NAME)
    if type(state) ~= "table" or state.Claim ~= Hook or state.Owner ~= owner or state.Off then
        return false
    end
    if state.Mode == "wrap" then
        return Aero.intact()
    end
    return true
end

function Hook.mode(): string?
    local state = Env.get(NAME)
    if type(state) ~= "table" or state.Claim ~= Hook or state.Off then
        return nil
    end
    return if state.Mode == "wrap" then "wrap" else "hook"
end

function Hook.remove()
    stopped = true
    local state = Env.get(NAME)
    if type(state) ~= "table" or state.Version ~= VERSION or state.Claim ~= Hook then
        return
    end
    if state.Mode == "wrap" then
        state.Off = true
        state.Owner = nil
        Aero.remove()
        Env.set(NAME, nil)
        return
    end
    state.Off = true
    state.Owner = nil
    if state.Broken then
        return
    end
    local current = rawNamecall()
    if current == nil or current ~= state.Wrapped then
        return
    end
    putBack(state)
    local seen = live(state)
    state.Off = true
    if not seen then
        Env.set(NAME, nil)
    end
end

return Hook
end
modules["interface"] = function(...)

local import: (string) -> any = ...
local Changelog: typeof(require("./changelog")) = import("changelog")
local Config: typeof(require("./config")) = import("config")
local GreenNote: typeof(require("./greennote")) = import("greennote")

local Interface = {}

local function studs(value: number): string
    local text = string.format("%.1f", value)
    return (string.gsub(text, "%.0$", "")) .. " studs"
end

local function fraction(value: number): string
    return string.format("%.2f", value)
end

local function milliseconds(value: number): string
    return string.format("%+d ms", math.floor(value + 0.5))
end

local function percent(value: number): string
    return string.format("%d%%", math.floor(value + 0.5))
end

local function number(value: number): string
    return tostring(math.floor(value + 0.5))
end

local function length(value: number): string
    return string.format("%d ms", math.floor(value + 0.5))
end

local function delay(value: number): string
    return if value <= 0 then "Instant" else string.format("%d ms", math.floor(value + 0.5))
end

local PRESET_FLAGS = {
    "AutoGreen", "TapShoot", "PerfectChance", "AutoCalibrate", "LayupGreen", "RimFront",
    "OpenShot", "OpenShotNumber", "OpenShotGlow", "GlowStrength", "OpenShotBall", "ContestRange", "ContestStyle", "ContestWho", "ContestFoeMark",
    "AutoShoot", "ShootRange", "ShootDelay", "OpenOnly", "OpenRange", "IgnoreContest", "MaxContest", "MinShot", "MaxShot", "PlantedShot",
    "AutoDunk", "DunkType", "DunkMove", "DunkRange", "DunkOpenOnly",
    "AutoGuard", "GuardMove", "AntiAnkle", "GuardTarget", "GuardRange", "GuardFacing", "GuardPredict", "GuardDelay",
    "AutoSteal", "StealRange", "StealAlways", "StealFacing", "AvoidFouls",
    "AutoBlock", "BlockStep", "ReadFakes", "BlockDelay",
    "AutoRebound", "ReboundRange", "BallMagnet", "MagnetRange",
    "ComboMoves", "DribbleCombo", "ComboOnce", "ComboGuarded", "AutoPass", "PassPressure", "AutoDribble", "DribbleRange",
    "AutoAnkle", "MoveKeys", "BlockDribbleKeys", "MovePad",
    "DribbleGlide", "DribbleGlideSpeed", "DribbleGlideStrength", "DribbleGlideTime", "DribbleEnhancer", "DribbleEnhancerAmount",
    "GatherGlide", "GatherGlideSpeed", "GatherGlideStrength", "GatherGlideTime",
    "ShotGlide", "ShotGlideSpeed", "ShotGlideStrength", "ShotGlideTime",
    "AlwaysSprint", "FullSpeed", "InfStamina", "CustomSpeed", "WalkSpeed", "NoStun", "NoDebounce", "NoCold",
    "MaxStats", "MaxAcceleration", "MaxBallHandle", "MaxLateral",
    "HideName", "HideEveryone", "HideRemove", "AutoSpot", "AutoQueue",
    "ThreePointLine", "DunkZones", "ShotRangeViz", "RangeViz", "Esp", "EspTeam", "EspStamina", "EspBallOnly", "EspDistance", "EspTextSize",
}
for _, entry in Config.MOVE_KEYS do
    table.insert(PRESET_FLAGS, "AutoMove" .. entry[2])
end

local function preset(on: { [string]: any }): { [string]: any }
    local values: { [string]: any } = {}
    for _, flag in PRESET_FLAGS do
        local default = Config.DEFAULTS[flag]
        values[flag] = if on[flag] ~= nil then on[flag] elseif type(default) == "boolean" and not Config.PARENT[flag] then false else default
    end
    return values
end

local function everythingOff(): { [string]: any }
    local values: { [string]: any } = {}
    for _, flag in PRESET_FLAGS do
        if type(Config.DEFAULTS[flag]) == "boolean" and not Config.PARENT[flag] then
            values[flag] = false
        end
    end
    return values
end

local function guardedMoves(values: { [string]: any }, picked: { string }): { [string]: any }
    for _, entry in Config.MOVE_KEYS do
        values["AutoMove" .. entry[2]] = table.find(picked, entry[2]) ~= nil
    end
    return values
end

function Interface.build(ui: any, actions: { [string]: any }?)
    local defaults = Config.DEFAULTS
    local function act(name: string, ...: any)
        local run = if actions then actions[name] else nil
        if type(run) == "function" then
            pcall(run, ...)
        end
    end

    local touch = false
    pcall(function()
        local input: any = game:GetService("UserInputService")
        touch = input.TouchEnabled == true and input.KeyboardEnabled ~= true
    end)
    local presets = {
        { Name = "Off", Values = everythingOff() },
        {
            Name = "Casual",
            Values = preset({
                AutoGreen = true, PerfectChance = 80, AutoCalibrate = true, LayupGreen = true, RimFront = true,
                OpenShot = true, OpenShotGlow = true, OpenShotNumber = false, ContestWho = false, GlowStrength = 40, ContestRange = 6,
                AutoGuard = true, GuardMove = false, AntiAnkle = false, GuardRange = 12, GuardPredict = 40, GuardDelay = 320,
                AutoRebound = true, ReboundRange = 7,
                ThreePointLine = true, Esp = true, EspTeam = false, EspStamina = true, EspBallOnly = true, EspDistance = 150, EspTextSize = 12,
            }),
        },
        {
            Name = "Legit",
            Values = guardedMoves(preset({
                AutoGreen = true, PerfectChance = 95, AutoCalibrate = true, LayupGreen = true, RimFront = true,
                OpenShot = true, OpenShotGlow = true, OpenShotNumber = true, ContestWho = true,
                AutoDunk = true, DunkType = Config.DUNK_BOTH, DunkMove = false, DunkRange = 25, DunkOpenOnly = true,
                AutoGuard = true, GuardMove = true, AntiAnkle = true, GuardTarget = Config.GUARD_BALL, GuardRange = 15, GuardPredict = 55, GuardDelay = 220,
                AutoSteal = true, StealRange = 6, StealAlways = false, StealFacing = true, AvoidFouls = true,
                AutoBlock = true, BlockStep = true, ReadFakes = true, BlockDelay = 40,
                AutoRebound = true, ReboundRange = 8,
                AutoAnkle = false,
                DribbleGlide = true, DribbleGlideSpeed = 10, DribbleGlideStrength = 25, DribbleGlideTime = 350,
                GatherGlide = true, GatherGlideSpeed = 12, GatherGlideStrength = 60, GatherGlideTime = 450,
                NoCold = true,
                ThreePointLine = true, DunkZones = true, Esp = true, EspTeam = false, EspStamina = true, EspDistance = 200,
            }), { "Crossover", "Hesitation" }),
        },
        {
            Name = "Full",
            Values = guardedMoves(preset({
                AutoGreen = true, TapShoot = true, PerfectChance = 100, AutoCalibrate = true, LayupGreen = true, RimFront = true,
                OpenShot = true, OpenShotNumber = true, OpenShotGlow = true, GlowStrength = 70, OpenShotBall = false, ContestRange = 6, ContestWho = true, ContestFoeMark = true,
                AutoShoot = true, ShootRange = 26, ShootDelay = 200, OpenOnly = true, OpenRange = 6, MaxContest = 35, PlantedShot = true,
                AutoDunk = true, DunkType = Config.DUNK_BOTH, DunkMove = true, DunkRange = 35, DunkOpenOnly = false,
                AutoGuard = true, GuardMove = true, AntiAnkle = true, GuardTarget = Config.GUARD_BALL, GuardRange = 20, GuardFacing = false, GuardPredict = 70, GuardDelay = 120,
                AutoSteal = true, StealRange = 8, StealAlways = false, StealFacing = true, AvoidFouls = true,
                AutoBlock = true, BlockStep = true, ReadFakes = true, BlockDelay = 0,
                AutoRebound = true, ReboundRange = 10, BallMagnet = true, MagnetRange = 14,
                ComboMoves = "Cross Tween", DribbleCombo = true, ComboOnce = false, ComboGuarded = true,
                AutoPass = true, PassPressure = 6, AutoDribble = true, DribbleRange = 8,
                AutoAnkle = true, MoveKeys = true, BlockDribbleKeys = false, MovePad = touch,
                DribbleGlide = true, DribbleGlideSpeed = 12, DribbleGlideStrength = 50, DribbleGlideTime = 400,
                DribbleEnhancer = true, DribbleEnhancerAmount = 0.05,
                GatherGlide = true, GatherGlideSpeed = 15, GatherGlideStrength = 100, GatherGlideTime = 500,
                ShotGlide = true, ShotGlideSpeed = 10, ShotGlideStrength = 60, ShotGlideTime = 440,
                AlwaysSprint = true, FullSpeed = true, InfStamina = true, CustomSpeed = true, WalkSpeed = 16,
                NoStun = true, NoDebounce = true, NoCold = true,
                MaxStats = true, MaxAcceleration = true, MaxBallHandle = true, MaxLateral = true,
                HideName = true, AutoSpot = true, AutoQueue = true,
                ThreePointLine = true, DunkZones = true, ShotRangeViz = true, RangeViz = true,
                Esp = true, EspTeam = true, EspStamina = true, EspBallOnly = false, EspDistance = 400, EspTextSize = 13,
            }), { "Crossover", "Hesitation", "Tween", "DoubleCrossover", "BehindBack", "Spin", "HalfSpin", "StepBack", "SnatchBack", "Breakdown", "DoubleBehindBack", "Combo", "SwitchHand" }),
        },
        {
            Name = "Blacktop 1s",
            Values = guardedMoves(preset({
                AutoGreen = true, PerfectChance = 100, AutoCalibrate = true, LayupGreen = true, RimFront = true,
                OpenShot = true, OpenShotNumber = true, OpenShotGlow = true, OpenShotBall = true, ContestRange = 5, ContestWho = false,
                AutoDunk = true, DunkType = Config.DUNK_BOTH, DunkRange = 30,
                AutoGuard = true, GuardMove = true, AntiAnkle = true, GuardTarget = Config.GUARD_BALL, GuardRange = 18, GuardPredict = 70, GuardDelay = 150,
                AutoSteal = true, StealRange = 7, StealFacing = true, AvoidFouls = true,
                AutoBlock = true, BlockStep = true, ReadFakes = true, BlockDelay = 0,
                AutoRebound = true, ReboundRange = 9,
                ComboMoves = "Hesi Cross", AutoDribble = true, DribbleRange = 7, AutoAnkle = true,
                DribbleGlide = true, DribbleGlideSpeed = 11, DribbleGlideStrength = 40, DribbleGlideTime = 380,
                GatherGlide = true, GatherGlideSpeed = 14, GatherGlideStrength = 90, GatherGlideTime = 500,
                ShotGlide = true, ShotGlideSpeed = 9, ShotGlideStrength = 50, ShotGlideTime = 420,
                FullSpeed = true, NoStun = true, NoCold = true,
                ThreePointLine = true, ShotRangeViz = true, RangeViz = true, Esp = true, EspStamina = true, EspBallOnly = true,
            }), { "Crossover", "Hesitation", "BehindBack", "StepBack" }),
        },
        {
            Name = "Slide",
            Values = guardedMoves(preset({
                AutoGreen = true, PerfectChance = 100, AutoCalibrate = true, LayupGreen = true, RimFront = true,
                OpenShot = true, OpenShotGlow = true, OpenShotNumber = true,
                ComboMoves = "Halo Spin", ComboGuarded = true, AutoDribble = true, DribbleRange = 8, AutoAnkle = true,
                DribbleGlide = true, DribbleGlideSpeed = 13, DribbleGlideStrength = 65, DribbleGlideTime = 450,
                DribbleEnhancer = true, DribbleEnhancerAmount = 0.07,
                GatherGlide = true, GatherGlideSpeed = 15, GatherGlideStrength = 100, GatherGlideTime = 600,
                ShotGlide = true, ShotGlideSpeed = 11, ShotGlideStrength = 75, ShotGlideTime = 500,
                AlwaysSprint = true, FullSpeed = true, NoStun = true, NoDebounce = true,
                MaxStats = true, MaxAcceleration = true, MaxBallHandle = true, MaxLateral = true,
                ThreePointLine = true, Esp = true, EspStamina = true,
            }), { "Spin", "HalfSpin", "BehindBack", "SnatchBack", "StepBack" }),
        },
        {
            Name = "Big Man",
            Values = guardedMoves(preset({
                AutoGreen = true, PerfectChance = 100, AutoCalibrate = true, LayupGreen = true, RimFront = true,
                OpenShot = true, OpenShotGlow = true, ContestRange = 7, ContestWho = true,
                AutoDunk = true, DunkType = Config.DUNK_BOTH, DunkMove = true, DunkRange = 35, DunkOpenOnly = false,
                AutoGuard = true, GuardMove = true, GuardTarget = Config.GUARD_NEAREST, GuardRange = 12, GuardPredict = 50, GuardDelay = 180,
                AutoBlock = true, BlockStep = true, ReadFakes = true, BlockDelay = 0,
                AutoRebound = true, ReboundRange = 13, BallMagnet = true, MagnetRange = 16,
                ComboMoves = "Big Drop Step", AutoPass = true, PassPressure = 5,
                GatherGlide = true, GatherGlideSpeed = 13, GatherGlideStrength = 80, GatherGlideTime = 450,
                NoStun = true, NoDebounce = true, NoCold = true,
                ThreePointLine = true, DunkZones = true, RangeViz = true, Esp = true, EspTeam = true, EspStamina = true,
            }), {}),
        },
    }
    local function presetCard(index: number, text: string, icon: string): { [string]: any }
        local values = presets[index].Values
        local function matches(): boolean
            for flag, value in values do
                if ui:get(flag) ~= value then
                    return false
                end
            end
            return true
        end
        return {
            Title = presets[index].Name,
            Icon = icon,
            Text = text,
            Active = matches,
            Callback = function(window: any)
                for flag, value in values do
                    ui:set(flag, value)
                end
                window:announce(presets[index].Name .. " preset applied")
            end,
        }
    end
    ui:home({
        QuickStart = {
            presetCard(2, "Auto Green, sometimes misses", "target"),
            presetCard(3, "Green, guard and glide", "shield"),
            presetCard(4, "Every helper, visual and status option on", "zap"),
            presetCard(1, "Every feature off", "eye"),
        },
    })

    local function toggle(name: string, flag: string): { [string]: any }
        return { Name = name, Flag = flag, Default = defaults[flag] }
    end
    local function slider(name: string, flag: string, low: number, high: number, step: number, format: ((number) -> string)?): { [string]: any }
        return { Name = name, Flag = flag, Min = low, Max = high, Step = step, Default = defaults[flag], Format = format }
    end
    local function note(text: string): { [string]: any }
        return { Type = "Note", Text = text }
    end

    local shootTab = ui:tab("Shoot")
    local shoot = shootTab:section("SHOOT")
    shoot:presets({ Name = "Preset", Presets = presets })
    shoot:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Auto Green",
                Text = "Lets go of your shot on the green, with E or your controller shoot button",
                Flag = "AutoGreen",
                Default = defaults.AutoGreen,
                Keywords = "release perfect timing shoot tap ping meter",
                Controls = {
                    slider("Release Timing", "GreenOffset", -60, 60, 1, milliseconds),
                    {
                        Name = "Tap To Shoot",
                        Flag = "TapShoot",
                        Default = defaults.TapShoot,
                        Keywords = "tap one tap shoot quick",
                        Info = {
                            Title = "Tap To Shoot",
                            Lines = {
                                "One quick tap of E or the controller shoot",
                                "button starts the shot and Auto Green",
                                "lets go on the green for you.",
                                "",
                                "Off: let go early and you get a pump fake",
                                "or hop step, like normal. Hold past the",
                                "game's fake point and Auto Green lets go",
                                "once, on the green.",
                            },
                            Width = 360,
                        },
                    },
                },
                Advanced = {
                    toggle("Auto Ping Compensation", "AutoPing"),
                    {
                        Name = "Manual Ping Compensation",
                        Flag = "PingComp",
                        Min = 0,
                        Max = 100,
                        Step = 5,
                        Default = defaults.PingComp,
                        Format = percent,
                        Disabled = function(): boolean
                            return ui:get("AutoPing") ~= false
                        end,
                    },
                    slider("Perfect Chance", "PerfectChance", 0, 100, 5, percent),
                    toggle("Self Calibrate", "AutoCalibrate"),
                    {
                        Type = "Button",
                        Name = "Reset Calibration",
                        Label = "Reset",
                        Callback = function()
                            act("resetCalibration")
                        end,
                    },
                    toggle("Time Layups and Dunks", "LayupGreen"),
                    toggle("Stay In Front Of Rim", "RimFront"),
                    {
                        Name = "Compatibility Fix",
                        Keywords = "safe mode compatibility executor hook",
                        Flag = "SafeMode",
                        Default = defaults.SafeMode,
                        Info = {
                            Title = "Compatibility Fix",
                            Lines = {
                                "Auto Green normally hooks into the game to let go",
                                "at the perfect time. Some executors cant do that.",
                                "",
                                "This turns the hook off. It only presses and",
                                "releases the shoot key, so it works on any executor.",
                                "",
                                "Turn it on if Auto Green errors or does nothing.",
                                "Your shots might be a tiny bit less perfect.",
                                },
                            Width = 360,
                        },
                    },
                },
            },
            {
                Title = "Shot Contest",
                Name = "Shot Contest",
                Text = "Shows how contested your shot is: open, contested or smothered",
                Flag = "OpenShot",
                Default = defaults.OpenShot,
                Keywords = "shot contest contested open look number defender",
                Controls = {
                    toggle("Contest Label Over Head", "OpenShotNumber"),
                    toggle("Contest Colors On Character", "OpenShotGlow"),
                },
                Advanced = {
                    slider("Glow Strength", "GlowStrength", 10, 100, 5, percent),
                    toggle("Only With Ball", "OpenShotBall"),
                    slider("Contest Range", "ContestRange", 3, 15, 0.5, studs),
                    { Type = "Dropdown", Name = "Label Style", Flag = "ContestStyle", Values = Config.CONTEST_STYLES, Default = defaults.ContestStyle },
                    toggle("Show Who Contests", "ContestWho"),
                    toggle("Mark The Contester", "ContestFoeMark"),
                    slider("Label Size", "ContestTextSize", 9, 24, 1, number),
                    slider("Label Height", "ContestHeight", 2, 8, 0.2, studs),
                    { Type = "Dropdown", Name = "Label Color", Flag = "ContestColorMode", Values = Config.CONTEST_COLORS, Default = defaults.ContestColorMode },
                    { Type = "Color", Name = "Custom Label Color", Flag = "ContestLabelColor", Default = defaults.ContestLabelColor },
                    slider("Label View Distance", "ContestViewRange", 20, 300, 10, studs),
                    slider("Label Opacity", "ContestOpacity", 0.2, 1, 0.05, fraction),
                },
            },
            {
                Title = "Auto Shoot",
                Text = "Takes the shot when you are open and in range",
                Flag = "AutoShoot",
                Default = defaults.AutoShoot,
                Controls = { slider("Shoot Range", "ShootRange", 8, 45, 1, studs) },
                Advanced = {
                    slider("Shoot Delay", "ShootDelay", 0, 1500, 50, delay),
                    toggle("Only When Open", "OpenOnly"),
                    slider("Open Range", "OpenRange", 2, 30, 1, studs),
                    slider("Ignore Contest", "IgnoreContest", 0, 100, 5, percent),
                    slider("Max Contest", "MaxContest", 0, 100, 5, percent),
                    slider("Min Shot Distance", "MinShot", 0, 60, 1, studs),
                    slider("Max Shot Distance", "MaxShot", 10, 120, 1, studs),
                    {
                        Name = "Planted Shot",
                        Flag = "PlantedShot",
                        Default = defaults.PlantedShot,
                        Keywords = "no moving shot stand still stationary planted",
                        Info = {
                            Title = "Planted Shot",
                            Lines = {
                                "Auto Shoot only shoots while you stand still,",
                                "and your jump shots go up as standing shots:",
                                "your move keys are paused from the press",
                                "until the shot leaves, so no moving shot.",
                                "Layups and dunks are left alone.",
                            },
                            Width = 360,
                        },
                    },
                    note("the defender check uses contest range from the shot contest card"),
                },
            },
            {
                Title = "Auto Dunk",
                Text = "Dunks from the right spot when a rim is ahead",
                Flag = "AutoDunk",
                Default = defaults.AutoDunk,
                Controls = {
                    { Type = "Dropdown", Name = "Dunk Type", Flag = "DunkType", Values = Config.DUNK_TYPES, Default = defaults.DunkType, Segment = true },
                },
                Advanced = {
                    toggle("Move Me To The Rim (!)", "DunkMove"),
                    slider("Dunk Range", "DunkRange", 10, 60, 1, studs),
                    toggle("Only When Open", "DunkOpenOnly"),
                    note("only when open uses open range from the auto shoot card"),
                },
            },
        },
    })

    local defendTab = ui:tab("Defend")
    local defend = defendTab:section("DEFEND")
    defend:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Auto Guard",
                Text = "Holds guard on your man once he is close and slides with him between him and the rim",
                Flag = "AutoGuard",
                Default = defaults.AutoGuard,
                Controls = {
                    toggle("Move With Him", "GuardMove"),
                    {
                        Name = "Anti Ankle Break",
                        Flag = "AntiAnkle",
                        Default = defaults.AntiAnkle,
                        Keywords = "ankle break crossover blow by recover",
                        Info = {
                            Title = "Anti Ankle Break",
                            Lines = {
                                "Gives ground when your man starts a move",
                                "and sprints you back in front after a blow by.",
                                "Works with Move With Him on.",
                            },
                            Width = 360,
                        },
                    },
                    { Type = "Dropdown", Name = "Guard", Flag = "GuardTarget", Values = Config.GUARD_TARGETS, Default = defaults.GuardTarget, Segment = true },
                },
                Advanced = {
                    slider("Guard Range", "GuardRange", 5, 40, 1, studs),
                    toggle("Guard Only When Facing", "GuardFacing"),
                    slider("Prediction", "GuardPredict", 0, 100, 5, percent),
                    slider("Reaction Delay", "GuardDelay", 0, 600, 10, delay),
                },
            },
            {
                Title = "Auto Steal",
                Text = "Reaches in on the handler while he stands still",
                Flag = "AutoSteal",
                Default = defaults.AutoSteal,
                Controls = { slider("Steal Range", "StealRange", 3, 15, 1, studs) },
                Advanced = {
                    toggle("Always Attempt", "StealAlways"),
                    toggle("Only When Facing", "StealFacing"),
                    toggle("Avoid Fouls", "AvoidFouls"),
                },
            },
            {
                Title = "Auto Block",
                Text = "Jumps on its own when you are in front of the shooter, timed to the release",
                Flag = "AutoBlock",
                Default = defaults.AutoBlock,
                Controls = { toggle("Step In", "BlockStep") },
                Advanced = {
                    toggle("Read Fakes", "ReadFakes"),
                    slider("Block Delay", "BlockDelay", 0, 400, 10, delay),
                },
            },
            {
                Title = "Auto Rebound",
                Text = "Jumps for a ball coming off the rim",
                Flag = "AutoRebound",
                Default = defaults.AutoRebound,
                Controls = { slider("Rebound Range", "ReboundRange", 3, 16, 1, studs) },
                Advanced = {
                    toggle("Ball Magnet (!)", "BallMagnet"),
                    slider("Magnet Range", "MagnetRange", 5, 50, 1, studs),
                },
            },
        },
    })

    local handleTab = ui:tab("Handle")
    local auto = handleTab:section("Auto Dribble")
    local moves = handleTab:section("Moves & Combos")
    local glides = handleTab:section("Glides")
    auto:cards({
        Columns = 1,
        Items = {
            {
                Title = "Auto Dribble",
                Text = "Does a move when a defender is on you, picked at random from the moves ticked below",
                Flag = "AutoDribble",
                Default = defaults.AutoDribble,
                Keywords = "auto dribble moves when guarded random select choose pick which moves",
                Controls = {
                    slider("Guarded Distance", "DribbleRange", 3, 15, 1, studs),
                    toggle("Stay Inbounds", "StayInbounds"),
                    note("never the same move twice in a row. it waits while loop combo is on"),
                },
            },
        },
    })
    local autoMoves: { { [string]: any } } = {}
    for _, entry in Config.MOVE_KEYS do
        table.insert(autoMoves, {
            Name = "Use " .. entry[1],
            Short = entry[1],
            Flag = "AutoMove" .. entry[2],
            Default = defaults["AutoMove" .. entry[2]],
            Requires = "AutoDribble",
            Keywords = "auto dribble moves",
        })
    end
    auto:chips({ Items = autoMoves })
    auto:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Auto Pass",
                Text = "Passes to an open teammate when a defender is on you",
                Flag = "AutoPass",
                Default = defaults.AutoPass,
                Keywords = "pass to open teammate ball handler",
                Controls = { slider("Pressure Distance", "PassPressure", 2, 15, 1, studs) },
            },
            {
                Title = "Auto Ankle Break",
                Text = "Crosses the other way the moment your defender leans or slides",
                Flag = "AutoAnkle",
                Default = defaults.AutoAnkle,
                Keywords = "ankle break crossover beat defender",
            },
        },
    })
    local padMoves: { { [string]: any } } = {}
    for _, entry in Config.PAD_MOVES do
        table.insert(padMoves, toggle("Use " .. entry[1], "PadMove" .. entry[2]))
    end
    table.insert(padMoves, note("Tap a button to play its move, tap as fast as you like. Hold it without moving to repeat the move. Drag a button to put it anywhere on the screen, it stays where you let go. Works with Move Keys off"))
    for _, entry in Config.PAD_MOVES do
        ui:flag("PadPos" .. entry[2] .. "X", defaults["PadPos" .. entry[2] .. "X"])
        ui:flag("PadPos" .. entry[2] .. "Y", defaults["PadPos" .. entry[2] .. "Y"])
    end
    moves:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Combos",
                Text = "Plays a chain of moves once per key press, or by itself while you are guarded",
                Keywords = "combo halo spin big man macro loop guarded auto play stop after one loop",
                Controls = {
                    { Type = "Dropdown", Name = "Combo", Flag = "ComboMoves", Values = Config.COMBO_NAMES, Default = defaults.ComboMoves },
                    { Type = "Button", Name = "Play Combo", Label = "Play", Bind = "PlayCombo", Callback = function()
                        act("playCombo")
                    end },
                },
                Advanced = {
                    toggle("Loop Combo", "DribbleCombo"),
                    toggle("Stop After One Loop", "ComboOnce"),
                    toggle("Only When Guarded", "ComboGuarded"),
                    toggle("Stay Inbounds", "ComboInbounds"),
                    note("only when guarded uses guarded distance from the auto dribble card"),
                },
            },
            {
                Title = "Move Keys",
                Text = "Press your own key to play a dribble move, bind them below",
                Flag = "MoveKeys",
                Default = defaults.MoveKeys,
                Name = "Move Keybinds",
                Keywords = "dribble crossover hesitation spin keys",
                Controls = {
                    toggle("Block Game Dribble Keys", "BlockDribbleKeys"),
                },
            },
            {
                Title = "Mobile Move Buttons",
                Text = "On screen dribble move buttons, tap to play, hold and drag to move each button",
                Flag = "MovePad",
                Default = defaults.MovePad,
                Keywords = "mobile phone touch buttons pad dribble move spin behind back step back combo on screen",
                Controls = {
                    slider("Pad Size", "PadSize", 50, 160, 5, percent),
                    slider("Pad Opacity", "PadOpacity", 15, 100, 5, percent),
                    toggle("Move All", "PadMoveAll"),
                    { Type = "Button", Name = "Reset Buttons", Label = "Reset", Callback = function()
                        act("resetPad")
                    end },
                },
                Advanced = padMoves,
            },
        },
    })
    local names: { [string]: string } = {}
    for _, entry in Config.MOVE_KEYS do
        names[entry[2]] = entry[1]
    end
    local tiles = {}
    for _, move in { "Crossover", "Hesitation", "Tween", "DoubleCrossover", "BehindBack", "Spin", "HalfSpin", "StepBack", "SnatchBack", "Breakdown", "DoubleBehindBack", "Combo", "SwitchHand" } do
        local inputs = Config.MOVE_INPUTS[move]
        table.insert(tiles, {
            Name = names[move] or move,
            Sub = "Right hand: " .. inputs.R .. "\nLeft hand: " .. inputs.L,
            Bind = "Move" .. move,
            Callback = function()
                act("playMove", move)
            end,
        })
    end
    moves:grid({ Items = tiles, Columns = 3, TileHeight = 78 })
    glides:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Dribble Glide",
                Text = "Keeps your speed through a dribble move, your move keys steer it",
                Flag = "DribbleGlide",
                Default = defaults.DribbleGlide,
                Controls = { slider("Top Speed", "DribbleGlideSpeed", 6, 15, 1, number) },
                Advanced = {
                    slider("Strength", "DribbleGlideStrength", 0, 100, 5, percent),
                    slider("Length", "DribbleGlideTime", 350, 1200, 10, length),
                },
            },
            {
                Title = "Dribble Enhancer",
                Text = "Every dribble move goes a bit farther on its own path, more space from your defender",
                Flag = "DribbleEnhancer",
                Default = defaults.DribbleEnhancer,
                Controls = { slider("Dribble Enhancer", "DribbleEnhancerAmount", 0, 0.25, 0.01, fraction) },
                Keywords = "dribble enhancer space physics stepback crossover spin",
            },
            {
                Title = "Gather Step Glide",
                Text = "Keeps your run speed through a hop step or gather, off inside layup range",
                Flag = "GatherGlide",
                Default = defaults.GatherGlide,
                Controls = { slider("Top Speed", "GatherGlideSpeed", 4, 16, 1, number) },
                Advanced = {
                    slider("Strength", "GatherGlideStrength", 0, 100, 5, percent),
                    slider("Length", "GatherGlideTime", 350, 1200, 10, length),
                },
            },
            {
                Title = "Shot Glide",
                Text = "Keeps you moving as your shot starts, never into layup range",
                Flag = "ShotGlide",
                Default = defaults.ShotGlide,
                Controls = { slider("Top Speed", "ShotGlideSpeed", 3, 16, 1, number) },
                Advanced = {
                    slider("Strength", "ShotGlideStrength", 0, 100, 5, percent),
                    slider("Length", "ShotGlideTime", 350, 1200, 10, length),
                },
            },
        },
    })

    local playerTab = ui:tab("Player")
    local player = playerTab:section("PLAYER")
    player:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Speed And Stamina",
                Text = "Sprinting and staying fast when tired",
                Keywords = "stamina client only",
                Controls = { toggle("Always Sprint", "AlwaysSprint"), toggle("Always Full Speed", "FullSpeed"), toggle("Full Stamina Bar", "InfStamina") },
                Advanced = { toggle("Custom Walk Speed (!)", "CustomSpeed"), slider("Walk Speed", "WalkSpeed", 8, 20, 1, number) },
            },
            {
                Title = "No Slowdowns",
                Text = "Clears what the game slows you down with",
                Keywords = "status stun debounce cold zone",
                Controls = { toggle("No Stun", "NoStun"), toggle("No Debounce", "NoDebounce"), toggle("No Cold Zone", "NoCold") },
            },
            {
                Title = "Max Movement Stats",
                Text = "Raises your acceleration, ball handle and lateral speed to 99 on your own client",
                Flag = "MaxStats",
                Default = defaults.MaxStats,
                Keywords = "acceleration ball handle handling lateral defense guard slide speed rating stats 99 max build",
                Controls = { toggle("Max Acceleration", "MaxAcceleration"), toggle("Max Ball Handle", "MaxBallHandle"), toggle("Max Lateral Speed", "MaxLateral") },
            },
            {
                Title = "Park",
                Text = "Takes a spot for you at the park courts",
                Keywords = "spot queue park join next game",
                Controls = {
                    toggle("Auto Take Spot", "AutoSpot"),
                    toggle("Auto Queue", "AutoQueue"),
                },
            },
            {
                Title = "Dead Server",
                Text = "Moves you to the emptiest public server of the place you are in",
                Keywords = "server finder hop empty dead low players boost badge",
                Controls = {
                    { Type = "Button", Name = "Find Dead Server", Label = "Find", Callback = function()
                        act("findServer")
                    end },
                },
            },
            {
                Title = "Privacy",
                Text = "Blurs your own username everywhere it shows",
                Keywords = "hide username name display blur streamer record remove custom text everyone",
                Controls = { toggle("Hide Username", "HideName") },
                Advanced = {
                    toggle("Apply To Everyone", "HideEveryone"),
                    toggle("Remove Instead Of Blur", "HideRemove"),
                    { Type = "Input", Name = "Custom Text", Flag = "HideText", Default = defaults.HideText, MaxLength = 24 },
                },
            },
        },
    })

    local visualTab = ui:tab("Visuals")
    local visual = visualTab:section("VISUALS")
    visual:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Court",
                Text = "Lines and zones drawn on the floor",
                Controls = { toggle("Three Point Line", "ThreePointLine"), toggle("Dunk Zones", "DunkZones"), toggle("Auto Shot Range", "ShotRangeViz"), toggle("My Ranges", "RangeViz") },
            },
            {
                Title = "Players",
                Text = "Names, positions and stamina over players",
                Flag = "Esp",
                Name = "Player ESP",
                Default = defaults.Esp,
                Controls = { toggle("Show Teammates", "EspTeam"), toggle("Show Stamina", "EspStamina"), toggle("Ball Handler Only", "EspBallOnly") },
                Advanced = {
                    slider("Max Distance", "EspDistance", 50, 600, 10, studs),
                    slider("Text Size", "EspTextSize", 9, 22, 1, number),
                },
            },
        },
    })
    visual:palette({
        Title = "Colors",
        Text = "The colors of the lines, rings and labels",
        Items = {
            { Type = "Color", Name = "Enemy", Flag = "ColorEnemy", Default = defaults.ColorEnemy },
            { Type = "Color", Name = "Teammate", Flag = "ColorTeam", Default = defaults.ColorTeam },
            { Type = "Color", Name = "Ball Holder", Flag = "ColorHolder", Default = defaults.ColorHolder },
            { Type = "Color", Name = "Steal Range", Flag = "StealColor", Default = defaults.StealColor },
            { Type = "Color", Name = "Guard Range", Flag = "GuardColor", Default = defaults.GuardColor },
            { Type = "Color", Name = "Block Range", Flag = "BlockColor", Default = defaults.BlockColor },
            { Type = "Color", Name = "Shot Range And Lines", Flag = "ShotColor", Default = defaults.ShotColor },
        },
    })

    local helpTab = ui:tab("Help")
    local help = helpTab:section("HELP")
    help:cards({
        Columns = 2,
        Pack = true,
        Items = {
            {
                Title = "Open And Hide",
                Text = "right shift opens and hides the menu, view on a controller",
                Keywords = "menu key open hide reopen right shift start hidden controller gamepad view share",
                Controls = { note("u can change the key in keybinds, with start hidden on the menu stays closed until u press it, on a controller view (share on playstation) always opens and hides it") },
            },
            {
                Title = "Controller",
                Text = "the whole menu works on an xbox or playstation controller",
                Keywords = "controller gamepad xbox playstation ps4 ps5 pad stick dpad button bind",
                Controls = { note("view opens the menu, the d-pad jumps between options and the left stick moves the dot, x (square) presses, hold it to drag, on a slider d-pad left and right changes it, b (circle) goes back or closes, lb and rb switch pages, the right stick and the triggers scroll, y (triangle) is right click. while the menu is open the game does not get ur buttons, a (cross) still reaches the game so dont use it in the menu. bind boxes take controller buttons too, view clears a bind") },
            },
            {
                Title = "Shooting",
                Text = "auto green and tap to shoot are on the shoot page",
                Keywords = "tap to shoot release timing ping green",
                Controls = { note("ping is the number in the watermark top left, auto ping sets the release for ur ping so keep release timing at 0 first, + is later and - is earlier, only move it 5 ms at a time if u keep seeing early or late, works with the shot meter hidden too, and with auto green on every dunk it takes is timed for u") },
            },
            {
                Title = "Ignore Contest",
                Text = "what it does for auto shoot",
                Keywords = "ignore contest open defender auto shoot anti contest",
                Controls = { note("its how much auto shoot and the open checks ignore defenders, the game still rates the shot by its own contest so its not an anti contest") },
            },
            {
                Title = "Combos",
                Text = "combos, loop combo and stop after one loop are on the handle page",
                Keywords = "combo loop stop after one loop guarded halo big signature",
                Controls = { note("play combo: bind a key and one press plays the chain once, loop combo plays it by itself, only when guarded waits for a defender inside guarded distance, stop after one loop turns the loop off after one run, big, halo and signature combos are in the list") },
            },
            {
                Title = "Move Keys",
                Text = "ur own keys for dribble moves",
                Keywords = "move keys block game dribble keys crossover",
                Controls = { note("block game dribble keys on means the games own dribble keys are fully turned off, off means only the keys u bind replace the games, the rest still work") },
            },
            {
                Title = "Auto Dribble",
                Text = "why it waits a bit before moving",
                Keywords = "auto dribble moves when guarded wait slow",
                Controls = { note("auto dribble only does a move with the ball, away from the rim, when a defender is inside guarded distance, so make that bigger if u want it to start earlier") },
            },
            {
                Title = "Auto Guard",
                Text = "how it moves u",
                Keywords = "guard slide move with him facing detection",
                Controls = { note("it reads where ur character is heading, slides with him and gives ground on a drive, it moves u with ur own move keys (the left stick on a controller) and the games guard key so no teleports, touching ur keys or stick takes over at once, nothing is fully undetectable so play like a person would") },
            },
            {
                Title = "Ankle Breaks",
                Text = "when auto ankle break and anti ankle break work",
                Keywords = "ankle break anti crossover blow by",
                Controls = { note("auto ankle break only works with the ball, away from the rim, when a defender is right in front of u, anti ankle break works with auto guard and move with him on") },
            },
            {
                Title = "Park",
                Text = "auto take spot and auto queue",
                Keywords = "spot queue park join next game",
                Controls = { note("auto take spot joins the spot u stand on so no more spamming e, auto queue takes a spot again when ur game ends") },
            },
            {
                Title = "Share Config",
                Text = "export code and import code",
                Keywords = "config share export import code copy paste preset blacktop slide big man",
                Controls = { note("export code copies ur settings as one short code, import code pastes someone elses, ready made blacktop 1s, slide and big man are in the preset row on the shoot page") },
            },
            {
                Title = "Keys",
                Text = "every feature has a bind box next to its switch",
                Keywords = "bind keybind toggle key",
                Controls = { note("press bind then the key or controller button u want, that key turns the feature on and off while u play, every controller button is also a game button so pick one u can spare") },
            },
        },
    })

    ui:updates({ Version = Changelog.VERSION, Date = Changelog.DATE, Groups = Changelog.GROUPS, History = Changelog.HISTORY, Closing = Changelog.CLOSING })

    GreenNote.attach(ui)
end

return Interface
end
modules["main"] = function(...)

local import: (string) -> any = ...
local Changelog: typeof(require("./changelog")) = import("changelog")
local Config: typeof(require("./config")) = import("config")
local Court: typeof(require("./court")) = import("court")
local Drive: typeof(require("./drive")) = import("drive")
local Env: typeof(require("./env")) = import("env")
local AutoGreen: typeof(require("./autogreen")) = import("autogreen")
local AutoShoot: typeof(require("./autoshoot")) = import("autoshoot")
local AutoDunk: typeof(require("./autodunk")) = import("autodunk")
local AutoBlock: typeof(require("./autoblock")) = import("autoblock")
local AutoRebound: typeof(require("./autorebound")) = import("autorebound")
local AutoPass: typeof(require("./autopass")) = import("autopass")
local AutoDribble: typeof(require("./autodribble")) = import("autodribble")
local BallMagnet: typeof(require("./ballmagnet")) = import("ballmagnet")
local Combo: typeof(require("./combo")) = import("combo")
local Contest: typeof(require("./contest")) = import("contest")
local Defense: typeof(require("./defense")) = import("defense")
local Esp: typeof(require("./esp")) = import("esp")
local Extras: typeof(require("./extras")) = import("extras")
local HideName: typeof(require("./hidename")) = import("hidename")
local Glide: typeof(require("./glide")) = import("glide")
local Enhancer: typeof(require("./enhancer")) = import("enhancer")
local Interface: typeof(require("./interface")) = import("interface")
local Moves: typeof(require("./moves")) = import("moves")
local Movepad: typeof(require("./movepad")) = import("movepad")
local Player: typeof(require("./player")) = import("player")
local RimGuard: typeof(require("./rimguard")) = import("rimguard")
local Rings: typeof(require("./rings")) = import("rings")
local Servers: typeof(require("./servers")) = import("servers")
local Stats: typeof(require("./stats")) = import("stats")

local REGISTRY = "__PracticalBasketballStop"
local READER = "__PBRead"
local MENU_ID = "Practical Basketball"
local HOOK_DELAY = 0.8

local COPY_FLAGS = { "AutoGreen", "AlwaysSprint", "AutoDribble", "DribbleCombo", "BlockDribbleKeys", "MoveKeys" }

type Map = { [string]: any }

local function reportMissing()
    local found: { [string]: any } = {
        getgenv = getgenv, hookmetamethod = hookmetamethod, newcclosure = newcclosure, getnamecallmethod = getnamecallmethod,
        checkcaller = checkcaller, gethui = gethui, request = request, isfile = isfile, readfile = readfile, writefile = writefile,
        makefolder = makefolder, isfolder = isfolder, setclipboard = setclipboard, queue_on_teleport = queue_on_teleport, Drawing = Drawing,
    }
    local order = { "getgenv", "hookmetamethod", "newcclosure", "getnamecallmethod", "checkcaller", "gethui", "request", "isfile", "readfile", "writefile", "makefolder", "isfolder", "setclipboard", "queue_on_teleport", "Drawing" }
    local missing: { string } = {}
    for _, name in order do
        if found[name] == nil then
            table.insert(missing, name)
        end
    end
    local say: any = if type(warn) == "function" then warn else print
    if #missing > 0 then
        say("[PB] this executor is missing: " .. table.concat(missing, ", ") .. ". The features that need them stay off, everything else runs")
    end
end

local LEFTOVERS: { [string]: string } = { OpenShot = "Highlight", OkloFloor = "Folder", OkloPad = "ScreenGui" }

local function sweepLeftovers()
    local places: { any } = {}
    if Env.gethui then
        local ok, hui = pcall(Env.gethui)
        if ok and hui then
            table.insert(places, hui)
        end
    end
    local got, core = pcall(game.GetService, game, "CoreGui")
    if got and core then
        table.insert(places, core)
    end
    local mine = Court.mine()
    if mine then
        table.insert(places, mine)
    end
    for _, place in places do
        pcall(function()
            for _, child in place:GetChildren() do
                local class = LEFTOVERS[child.Name]
                if class and child:IsA(class) then
                    child:Destroy()
                end
            end
        end)
    end
end

local function stopPrevious()
    local previous = Env.get(REGISTRY)
    local instances = Env.get("OkloUIInstances")
    local menu = if type(instances) == "table" then instances[MENU_ID] else nil
    if type(menu) == "table" and type(menu.teardown) == "function" then
        pcall(menu.teardown, menu)
    end
    if type(previous) == "function" then
        pcall(previous)
    end
end

return function(OkloUI: any, reload: () -> (), Loader: any): Map?
    stopPrevious()
    pcall(reportMissing)
    pcall(sweepLeftovers)
    Court.Closing = false
    local running = true
    local hookAt = os.clock() + HOOK_DELAY
    local ui: any

    local function raw(flag: string): any
        local value = ui:get(flag)
        if value == nil then
            return Config.DEFAULTS[flag]
        end
        return value
    end

    local function read(flag: string): any
        if not running or not ui then
            return false
        end
        local value = raw(flag)
        local parent = Config.PARENT[flag]
        if parent and value == true and raw(parent) ~= true then
            return false
        end
        return value
    end

    local function notify(text: string)
        if running and ui then
            pcall(ui.Window.announce, ui.Window, text)
        end
    end

    local function write(flag: string, value: any)
        if running and ui then
            pcall(ui.set, ui, flag, value)
        end
    end

    Env.set(READER, read)

    local autoGreen = AutoGreen.new(read, notify)
    local player = Player.new(read)
    local defense = Defense.new(read, player)
    local autoShoot = AutoShoot.new(read, autoGreen)
    local autoBlock = AutoBlock.new(read)
    local autoRebound = AutoRebound.new(read)
    local autoPass = AutoPass.new(read)
    local autoDribble = AutoDribble.new(read)
    local ballMagnet = BallMagnet.new(read)
    local combo = Combo.new(read, write)
    local glide = Glide.new(read)
    local enhancer = Enhancer.new(read)
    local esp = Esp.new(read)
    local rings = Rings.new(read)
    local contest = Contest.new(read, autoGreen)
    local moves = Moves.new(read)
    local movepad = Movepad.new(read, write, function(move: string): boolean
        return moves:play(move, true)
    end, function(): boolean
        if combo.Once ~= nil then
            return false
        end
        combo:playOnce()
        return true
    end)
    autoGreen.BlockDribble = function(args: any): boolean
        return moves:blocks(args)
    end
    autoGreen.BlockPass = function(): boolean
        local check = Court.MenuPad
        return type(check) == "function" and check() == true
    end
    local autoDunk = AutoDunk.new(read, autoGreen, player)
    autoShoot.AutoDunk = autoDunk
    autoShoot.Defense = defense
    autoShoot.Contest = contest
    autoDunk.Defense = defense
    local rimGuard = RimGuard.new(read, autoGreen)
    local extras = Extras.new(read)
    local stats = Stats.new(read)
    local hideName = HideName.new(read, function(state: boolean, cover: string?)
        local window: any = ui
        if window and type(window.hideNames) == "function" then
            window:hideNames(state, cover)
        end
    end)
    local connections: { any } = {}
    local parts: { any } = { autoGreen, defense, autoShoot, autoDunk, autoBlock, autoRebound, autoPass, autoDribble, combo, ballMagnet, player, contest, extras, stats, hideName, movepad }
    local closing: { any } = { defense, autoDunk, ballMagnet, player, contest, extras, stats, hideName, movepad, enhancer, autoGreen }

    local function sweep()
        for _, part in closing do
            pcall(part.shutdown, part)
        end
        pcall(Drive.stop)
        pcall(Court.stop)
    end

    local function stop()
        if not running then
            return
        end
        running = false
        Court.Closing = true
        if Env.get(REGISTRY) ~= nil then
            Env.set(REGISTRY, nil)
        end
        for _, link in connections do
            pcall(link.Disconnect, link)
        end
        table.clear(connections)
        pcall(rings.clear, rings)
        sweep()
        if Env.get(READER) == read then
            Env.set(READER, nil)
        end
        task.delay(0.6, sweep)
    end

    ui = OkloUI.new({
        Title = "oklo: PB",
        Subtitle = "basketball",
        Version = Changelog.VERSION,
        Changelog = Changelog,
        Id = MENU_ID,
        Folder = "oklo scripts/practicalbasketball",
        Logo = { Emblem = true },
        Footer = "oklo",
        Discord = "https://discord.gg/oklo",
        FirstRunInvite = true,
        Thanks = true,
        Width = 838,
        Height = 580,
        SidebarWidth = 200,
        BoldTitles = true,
        Theme = "Default",
        OnUnload = stop,
        OnReload = reload,
    })

    Court.MenuPad = function(): boolean
        local window = ui and ui.Window
        local pad = if type(window) == "table" then window.Pad else nil
        return running and type(pad) == "table" and pad.Live == true
    end

    if type(Loader) == "table" and type(Loader.teleport) == "function" then
        pcall(Loader.teleport, function()
            return running and ui.Window.State.AutoReload ~= false
        end)
    end

    local built, failure = pcall(Interface.build, ui, {
        resetCalibration = function()
            autoGreen:resetCalibration()
        end,
        playCombo = function()
            combo:playOnce()
        end,
        playMove = function(move: string)
            moves:play(move)
        end,
        findServer = function()
            Servers.join(notify)
        end,
        resetPad = function()
            for _, entry in Config.PAD_MOVES do
                write("PadPos" .. entry[2] .. "X", -1)
                write("PadPos" .. entry[2] .. "Y", -1)
            end
        end,
        flip = function(flag: string, name: string)
            local value = ui:get(flag) ~= true
            ui:set(flag, value)
            notify(name .. (if value then " on" else " off"))
        end,
        notify = notify,
        status = function(): string
            if read("AutoGreen") ~= true then
                return "Auto Green is off"
            end
            return "Auto Green: on, press or hold E or your controller shoot button and it lets go on the green"
        end,
    })
    if not built then
        warn("[PB] menu build: " .. tostring(failure))
    end
    pcall(Court.start)
    pcall(autoGreen.bind, autoGreen)

    local sanitizeAt = 0
    local function sanitize()
        for flag, default in Config.DEFAULTS do
            local value = ui:get(flag)
            if value ~= nil then
                local want = typeof(default)
                local bad = typeof(value) ~= want or (want == "number" and value ~= value)
                local choices = Config.CHOICES[flag]
                if not bad and choices and not table.find(choices, value) then
                    bad = true
                end
                if bad then
                    pcall(ui.set, ui, flag, default)
                end
            end
        end
    end

    local runService: any = game:GetService("RunService")
    table.insert(connections, runService.Heartbeat:Connect(function(delta: any)
        if not running then
            return
        end
        local now = os.clock()
        local dt = if type(delta) == "number" then delta else 1 / 60
        if now >= sanitizeAt then
            sanitizeAt = now + 1
            pcall(sanitize)
        end
        pcall(Court.refresh, now)
        if not autoGreen.HookBound and not autoGreen.Binding and now >= hookAt then
            local wanted = false
            for _, flag in COPY_FLAGS do
                if read(flag) == true then
                    wanted = true
                    break
                end
            end
            local allowHook = false
            if wanted and (not autoGreen.Hooked or (allowHook and not autoGreen.TriedHook)) then
                task.spawn(autoGreen.hook, autoGreen, allowHook)
            end
        end
        for _, part in parts do
            pcall(part.step, part, now, dt)
        end
        pcall(enhancer.step, enhancer, glide)
    end))
    local function beforePhysics(first: any, second: any)
        if not running then
            return
        end
        local dt = if type(second) == "number" then second elseif type(first) == "number" then first else 1 / 60
        local now = os.clock()
        local mine = Court.Mine
        local hands = mine ~= nil and Court.held(mine)
        Court.proxy()
        local function run(name: string, fn: any, ...: any)
            pcall(fn, ...)
        end
        run("drive begin", Drive.begin, now)
        if not hands then
            run("glide", glide.physics, glide)
            run("player speed", player.physics, player)
            run("planted shot", autoGreen.physics, autoGreen)
        end
        run("drive", Drive.finish, now, dt)
        if not hands then
            run("rimguard", rimGuard.physics, rimGuard)
        end
    end
    local stepped, signal = pcall(function(): any
        return runService.PreSimulation
    end)
    pcall(function()
        table.insert(connections, (if stepped and signal then signal else runService.Stepped):Connect(beforePhysics))
    end)
    ui:onFrame(function(frame: Map)
        if not running then
            return
        end
        local canvas = frame.Canvas
        pcall(esp.draw, esp, canvas, frame.Chip)
        pcall(rings.draw, rings, canvas)
        pcall(contest.draw, contest, canvas, frame.Chip)
    end)
    ui:start()
    Env.set(REGISTRY, function()
        stop()
        pcall(ui.unload, ui)
    end)

    local api: Map = {}
    function api.Stop()
        stop()
        pcall(ui.unload, ui)
    end
    function api.PlayMove(move: string): boolean
        return moves:play(move)
    end
    function api.PlayCombo()
        combo:playOnce()
    end
    function api.Contest(): (number, number, boolean)
        return contest.Value, contest.Gap, contest.Open
    end
    function api.Glow(): number
        return contest.Glow
    end
    function api.Block(): Map
        return autoBlock.Stats
    end
    return api
end
end
modules["movepad"] = function(...)

local import: (string) -> any = ...
local Config: typeof(require("./config")) = import("config")
local Env: typeof(require("./env")) = import("env")

local Movepad = {}
Movepad.__index = Movepad

local NAME = "OkloPad"
local DARK = Color3.fromRGB(22, 24, 30)
local LIT = Color3.fromRGB(70, 76, 92)
local BRIGHT = Color3.fromRGB(104, 112, 138)
local WHITE = Color3.fromRGB(255, 255, 255)
local BUTTON_WIDTH = 104
local BUTTON_HEIGHT = 62
local GAP = 6
local TEXT_SIZE = 16
local HOLD_DELAY = 0.35
local DRAG_DISTANCE = 6
local LIFT = 1.1
local COLUMNS = 2
local UNSET = -1
local STALE = -9
local PENDING = 0.8
local LEVEL = 2000

local inputService: any = game:GetService("UserInputService")

local SLOTS: { [string]: number } = {}
do
    local order: { string } = {}
    for _, entry in Config.PAD_MOVES do
        if Config.PAD_ON[entry[2]] == true then
            table.insert(order, entry[2])
        end
    end
    for _, entry in Config.PAD_MOVES do
        if Config.PAD_ON[entry[2]] ~= true then
            table.insert(order, entry[2])
        end
    end
    for index, id in order do
        SLOTS[id] = index - 1
    end
end

local function holder(): any?
    local hui = Env.gethui
    if hui then
        local ok, folder = pcall(hui)
        if ok and folder and not folder:IsA("ScreenGui") then
            return folder
        end
    end
    local ok, core = pcall(game.GetService, game, "CoreGui")
    if ok and core then
        return core
    end
    local players: any = game:GetService("Players")
    local gui = if players.LocalPlayer then players.LocalPlayer:FindFirstChildOfClass("PlayerGui") else nil
    return gui
end

local function same(first: any, second: any): boolean
    if first == second then
        return true
    end
    local click = Enum.UserInputType.MouseButton1
    return first.UserInputType == click and second.UserInputType == click
end

local function pressed(input: any): boolean
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function following(button: any, input: any): boolean
    local held = button.Input
    if not held then
        return false
    end
    if held == input then
        return true
    end
    return held.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement
end

function Movepad.new(read: (string) -> any, write: (string, any) -> (), play: (string) -> boolean, combo: () -> boolean): any
    return setmetatable({
        Read = read,
        Write = write,
        Play = play,
        Combo = combo,
        Gui = nil :: any,
        Buttons = {} :: { any },
        Links = {} :: { any },
        Key = "",
        Width = 0,
        Height = 0,
        Gap = 0,
        View = Vector2.zero,
        Shade = "",
    }, Movepad)
end

function Movepad.wanted(self: any): { { string } }
    local list: { { string } } = {}
    for _, entry in Config.PAD_MOVES do
        if self.Read("PadMove" .. entry[2]) == true then
            table.insert(list, entry)
        end
    end
    return list
end

function Movepad.scale(self: any): number
    local value = tonumber(self.Read("PadSize")) or Config.DEFAULTS.PadSize
    return math.clamp(value, 50, 160) / 100
end

function Movepad.opacity(self: any): number
    local value = tonumber(self.Read("PadOpacity")) or Config.DEFAULTS.PadOpacity
    return math.clamp(value, 15, 100) / 100
end

function Movepad.fire(self: any, button: any): boolean
    local ok, result = pcall(function(): boolean
        if button.Move == "RunCombo" then
            return self.Combo()
        end
        return self.Play(button.Move)
    end)
    return ok and result == true
end

function Movepad.press(self: any, button: any, input: any)
    local now = os.clock()
    button.Input = input
    button.Held = true
    button.HoldAt = now + HOLD_DELAY
    button.Start = Vector2.new(input.Position.X, input.Position.Y)
    if not self:fire(button) then
        button.Pending = now
    end
end

function Movepad.release(self: any, button: any)
    button.Input = nil
    button.Held = false
    button.Pending = nil
end

function Movepad.startDrag(self: any, button: any, point: Vector2)
    local group: { any } = if self.Read("PadMoveAll") == true then self.Buttons else { button }
    for _, member in group do
        local position = member.Object.Position
        member.Origin = Vector2.new(position.X.Offset - self.Width / 2, position.Y.Offset - self.Height / 2)
        member.Lifted = true
    end
    button.Dragging = true
    button.Pending = nil
    button.Group = group
    button.Start = point
    self:paint(self:opacity())
end

function Movepad.moveDrag(self: any, button: any, point: Vector2)
    local group: { any }? = button.Group
    local gui = self.Gui
    if not group or not gui then
        return
    end
    local view: Vector2 = gui.AbsoluteSize
    local maxX = view.X - self.Width
    local maxY = view.Y - self.Height
    local delta = point - button.Start
    local lowX, highX, lowY, highY = -math.huge, math.huge, -math.huge, math.huge
    for _, member in group do
        lowX = math.max(lowX, -member.Origin.X)
        highX = math.min(highX, maxX - member.Origin.X)
        lowY = math.max(lowY, -member.Origin.Y)
        highY = math.min(highY, maxY - member.Origin.Y)
    end
    local shiftX = if lowX <= highX then math.floor(math.clamp(delta.X, lowX, highX) + 0.5) else 0
    local shiftY = if lowY <= highY then math.floor(math.clamp(delta.Y, lowY, highY) + 0.5) else 0
    for _, member in group do
        member.Object.Position = UDim2.fromOffset(member.Origin.X + shiftX + self.Width / 2, member.Origin.Y + shiftY + self.Height / 2)
    end
end

function Movepad.track(self: any, button: any, point: Vector2)
    if button.Dragging then
        self:moveDrag(button, point)
        return
    end
    if (point - button.Start).Magnitude > DRAG_DISTANCE then
        self:startDrag(button, point)
    end
end

function Movepad.finishDrag(self: any, button: any)
    local group: { any }? = button.Group
    button.Group = nil
    button.Dragging = false
    local gui = self.Gui
    if not group or not gui then
        return
    end
    local view: Vector2 = gui.AbsoluteSize
    local freeX = math.max(view.X - self.Width, 0)
    local freeY = math.max(view.Y - self.Height, 0)
    for _, member in group do
        local position = member.Object.Position
        local left = position.X.Offset - self.Width / 2
        local top = position.Y.Offset - self.Height / 2
        local fractionX = if freeX > 0 then math.clamp(left / freeX, 0, 1) else 0
        local fractionY = if freeY > 0 then math.clamp(top / freeY, 0, 1) else 0
        member.Lifted = false
        member.LX = STALE
        member.LY = STALE
        self.Write("PadPos" .. member.Move .. "X", math.floor(fractionX * 10000 + 0.5) / 10000)
        self.Write("PadPos" .. member.Move .. "Y", math.floor(fractionY * 10000 + 0.5) / 10000)
    end
end

function Movepad.destroy(self: any)
    for _, link in self.Links do
        pcall(link.Disconnect, link)
    end
    table.clear(self.Links)
    table.clear(self.Buttons)
    local gui = self.Gui
    self.Gui = nil
    self.Key = ""
    self.Shade = ""
    self.View = Vector2.zero
    if gui then
        pcall(function()
            gui:Destroy()
        end)
    end
end

function Movepad.build(self: any, list: { { string } }, scale: number)
    local parent = holder()
    if not parent then
        return
    end
    local buttonWidth = math.floor(BUTTON_WIDTH * scale / 2) * 2
    local buttonHeight = math.floor(BUTTON_HEIGHT * scale / 2) * 2
    local made, gui = pcall(function(): any
        local screen = Instance.new("ScreenGui")
        screen.Name = NAME
        screen.ResetOnSpawn = false
        screen.IgnoreGuiInset = true
        screen.DisplayOrder = LEVEL
        screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        for _, entry in list do
            local button = Instance.new("TextButton")
            button.Name = entry[2]
            button.AutoButtonColor = false
            button.AnchorPoint = Vector2.new(0.5, 0.5)
            button.BackgroundColor3 = DARK
            button.BorderSizePixel = 0
            button.Active = true
            button.Font = Enum.Font.GothamBold
            button.Text = entry[1]
            button.TextColor3 = WHITE
            button.TextSize = math.max(math.floor(TEXT_SIZE * scale), 8)
            button.TextWrapped = true
            button.Size = UDim2.fromOffset(buttonWidth, buttonHeight)
            button.Position = UDim2.fromOffset(-1000, -1000)
            button.Parent = screen
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, math.floor(14 * scale))
            corner.Parent = button
            local stroke = Instance.new("UIStroke")
            stroke.Color = WHITE
            stroke.Transparency = 0.82
            stroke.Thickness = 1.5
            stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            stroke.Parent = button
        end
        screen.Parent = parent
        return screen
    end)
    if not made or not gui then
        return
    end
    self.Gui = gui
    self.Width = buttonWidth
    self.Height = buttonHeight
    self.Gap = math.max(math.floor(GAP * scale), 3)
    self.View = Vector2.zero
    for _, entry in list do
        local object = gui:FindFirstChild(entry[2])
        if object then
            local button = {
                Move = entry[2],
                Object = object,
                Input = nil :: any,
                Held = false,
                HoldAt = 0,
                Start = Vector2.zero,
                Origin = Vector2.zero,
                Pending = nil :: number?,
                Dragging = false,
                Lifted = false,
                Group = nil :: any,
                Slot = SLOTS[entry[2]] or 0,
                LX = STALE,
                LY = STALE,
                Shade = "",
            }
            table.insert(self.Buttons, button)
            table.insert(self.Links, object.InputBegan:Connect(function(input: any)
                if pressed(input) and not button.Input then
                    self:press(button, input)
                end
            end))
        end
    end
    table.insert(self.Links, inputService.InputChanged:Connect(function(input: any)
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        local point = Vector2.new(input.Position.X, input.Position.Y)
        for _, button in self.Buttons do
            if button.Held and following(button, input) then
                self:track(button, point)
            end
        end
    end))
    table.insert(self.Links, inputService.InputEnded:Connect(function(input: any)
        for _, button in self.Buttons do
            if button.Input and same(button.Input, input) then
                if button.Dragging then
                    self:finishDrag(button)
                end
                self:release(button)
            end
        end
    end))
    self.Key = ""
end

function Movepad.paint(self: any, opacity: number)
    for _, button in self.Buttons do
        local lifted: boolean = button.Lifted
        local state = if lifted then "2" elseif button.Held then "1" else "0"
        local shade = state .. string.format("%.2f", opacity)
        if button.Shade ~= shade then
            button.Shade = shade
            local object = button.Object
            object.BackgroundColor3 = if lifted then BRIGHT elseif button.Held then LIT else DARK
            object.BackgroundTransparency = if lifted then math.min(1 - opacity, 0.12) else 1 - opacity
            object.TextTransparency = if lifted then 0 else (1 - opacity) * 0.5
            object.ZIndex = if lifted then 5 else 1
            local factor = if lifted then LIFT else 1
            object.Size = UDim2.fromOffset(math.floor(self.Width * factor / 2) * 2, math.floor(self.Height * factor / 2) * 2)
            local stroke = object:FindFirstChildOfClass("UIStroke")
            if stroke then
                stroke.Transparency = if lifted then 0 else 1 - opacity * 0.18
                stroke.Thickness = if lifted then 2 else 1.5
            end
        end
    end
end

function Movepad.place(self: any)
    local gui = self.Gui
    if not gui then
        return
    end
    local view: Vector2 = gui.AbsoluteSize
    local resized = view ~= self.View
    self.View = view
    local width: number = self.Width
    local height: number = self.Height
    local gap: number = self.Gap
    local freeX = math.max(view.X - width, 0)
    local freeY = math.max(view.Y - height, 0)
    local gridWidth = COLUMNS * width + (COLUMNS - 1) * gap
    local gridHeight = 2 * height + gap
    local anchorX = math.floor(math.clamp(tonumber(Config.DEFAULTS.PadX) or 0.74, 0, 1) * math.max(view.X - gridWidth, 0))
    local anchorY = math.floor(math.clamp(tonumber(Config.DEFAULTS.PadY) or 0.42, 0, 1) * math.max(view.Y - gridHeight, 0))
    for _, button in self.Buttons do
        if not button.Lifted then
            local fractionX = tonumber(self.Read("PadPos" .. button.Move .. "X")) or UNSET
            local fractionY = tonumber(self.Read("PadPos" .. button.Move .. "Y")) or UNSET
            if resized or fractionX ~= button.LX or fractionY ~= button.LY then
                button.LX = fractionX
                button.LY = fractionY
                local left: number
                local top: number
                if fractionX >= 0 and fractionY >= 0 then
                    left = math.floor(math.min(fractionX, 1) * freeX + 0.5)
                    top = math.floor(math.min(fractionY, 1) * freeY + 0.5)
                else
                    local slot: number = button.Slot
                    left = anchorX + (slot % COLUMNS) * (width + gap)
                    top = anchorY + math.floor(slot / COLUMNS) * (height + gap)
                end
                left = math.clamp(left, 0, freeX)
                top = math.clamp(top, 0, freeY)
                button.Object.Position = UDim2.fromOffset(left + width / 2, top + height / 2)
            end
        end
    end
end

function Movepad.step(self: any, now: number)
    if self.Read("MovePad") ~= true then
        if self.Gui then
            self:destroy()
        end
        return
    end
    if self.Gui and self.Gui.Parent == nil then
        self:destroy()
    end
    local list = self:wanted()
    local scale = self:scale()
    local ids: { string } = {}
    for _, entry in list do
        table.insert(ids, entry[2])
    end
    local key = table.concat(ids, ",") .. "|" .. string.format("%.2f", scale)
    if self.Gui and key ~= self.Key then
        self:destroy()
    end
    if not self.Gui then
        self:build(list, scale)
        if not self.Gui then
            return
        end
        self.Key = key
    end
    self:place()
    self:paint(self:opacity())
    local waiting = false
    for _, button in self.Buttons do
        local pending: number? = button.Pending
        if pending and now - pending > PENDING then
            button.Pending = nil
        elseif pending then
            if self:fire(button) then
                button.Pending = nil
            else
                waiting = true
            end
        end
    end
    if waiting then
        return
    end
    for _, button in self.Buttons do
        if button.Held and not button.Dragging and now >= button.HoldAt then
            self:fire(button)
        end
    end
end

function Movepad.shutdown(self: any)
    self:destroy()
end

return Movepad
end
modules["moves"] = function(...)

local import: (string) -> any = ...
local Config: typeof(require("./config")) = import("config")
local Court: typeof(require("./court")) = import("court")

local Moves = {}
Moves.__index = Moves

local GAP = 0.18

function Moves.new(read: (string) -> any): any
    return setmetatable({ Read = read, Last = -math.huge }, Moves)
end

function Moves.play(self: any, move: string, pad: boolean?): boolean
    if pad ~= true and self.Read("MoveKeys") ~= true then
        return false
    end
    local mine = Court.Mine
    local keys = Config.MOVE_INPUTS[move]
    if not mine or not keys or not Court.HasBall then
        return false
    end
    local action = mine:GetAttribute("Action")
    if (action ~= "" and action ~= nil) or not Court.free(mine) or mine:GetAttribute("Debounce") == true or Court.HandsOff then
        return false
    end
    local now = os.clock()
    if now - self.Last < GAP then
        return false
    end
    local remote = Court.input("Dribble")
    if not remote then
        return false
    end
    self.Last = now
    local sprint = Court.sprintHeld() or mine:GetAttribute("Sprinting") == true
    return Court.send(remote, keys[if mine:GetAttribute("Hand") == "L" then "L" else "R"], sprint, Court.heading() or Vector3.zero)
end

function Moves.blocks(self: any, args: any): boolean
    if self.Read("BlockDribbleKeys") ~= true or type(args) ~= "table" then
        return false
    end
    local keys = args[1]
    return type(keys) == "string" and string.match(keys, "^[ZCXV]+$") ~= nil
end

return Moves
end
modules["player"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Drive: typeof(require("./drive")) = import("drive")

local Player = {}
Player.__index = Player

local DEBOUNCES = { "Debounce", "DodgeDebounce", "BoxoutPushDebounce" }

local FORMS: { (any) -> ...any } = {
    function(_: any): ...any
        return true
    end,
    function(_: any): ...any
        return { Sprinting = true }
    end,
    function(_: any): ...any
        return { Sprint = true }
    end,
}
local RELEASES: { any } = { false, { Sprinting = false }, { Sprint = false } }

local GAME_CAP = 17
local LIMIT = 27
local MAX_STAMINA = 100
local FREED_TIME = 2
local STUN_WAIT = 0.4
local WALK_CLEAR = 1

local function sprinting(mine: any): boolean
    return mine.Parent ~= nil and mine:GetAttribute("Sprinting") == true
end

function Player.new(read: (string) -> any): any
    return setmetatable({
        Read = read,
        LastSprint = -math.huge,
        LastRelease = -math.huge,
        Releases = 0,
        Pressed = false,
        WantSprint = 0,
        Native = {} :: { [string]: number },
        Watched = nil :: any,
        Link = nil :: any,
        Real = nil :: number?,
        RealAt = 0,
        Sent = nil :: Vector3?,
    }, Player)
end

function Player.fill(self: any, mine: any)
    local value = mine:GetAttribute("Stamina")
    if type(value) ~= "number" or Court.HandsOff or Court.handsOff(mine) then
        return
    end
    local top = mine:GetAttribute("MaxStamina")
    local full = if type(top) == "number" and top > 0 then top else MAX_STAMINA
    if value < full - 0.01 then
        self.WroteAt = os.clock()
        self.Wrote = full
        mine:SetAttribute("Stamina", full)
    end
end

function Player.step(self: any, now: number)
    local mine = Court.Mine
    if not mine then
        return
    end
    local read = self.Read
    local infinite = read("InfStamina") == true
    if read("FullSpeed") == true or infinite then
        self:watch(mine)
    elseif self.Link then
        self:unwatch()
    end
    if infinite then
        self:fill(mine)
    end
    local action = mine:GetAttribute("Action")
    local walked = action == "Moving" or action == "Fouled" or action == "Inbounding"
    local freed = self.Freed
    if freed and (freed.Character ~= mine or now - freed.At > FREED_TIME) then
        freed = nil
        self.Freed = nil
    end
    local stunned = mine:GetAttribute("Stunned") == true
    if not stunned then
        self.StunAt = nil
    elseif not self.StunAt then
        self.StunAt = now
    end
    if walked or Court.Dead then
        if freed and walked then
            self.Freed = nil
            if mine:GetAttribute("Stunned") == false then
                self.Restored = mine
                mine:SetAttribute("Stunned", true)
            end
            if freed.CanMove and mine:GetAttribute("CanMove") == true then
                mine:SetAttribute("CanMove", false)
            end
        end
    elseif read("NoStun") == true and stunned and now - (self.StunAt or now) >= STUN_WAIT and not Court.Foul and now - Court.WalkAt >= WALK_CLEAR then
        mine:SetAttribute("Stunned", false)
        local gave = false
        if mine:GetAttribute("CanMove") == false and (action == "" or action == nil or action == "Stunned") then
            mine:SetAttribute("CanMove", true)
            gave = true
        end
        self.Freed = { Character = mine, At = now, CanMove = gave }
    end
    if self.Restored and not walked then
        if self.Restored ~= mine or mine:GetAttribute("Stunned") ~= true then
            self.Restored = nil
        elseif mine:GetAttribute("CanMove") == true then
            mine:SetAttribute("Stunned", false)
            self.Restored = nil
        end
    end
    if Court.HandsOff or Court.handsOff(mine) then
        return
    end
    if read("NoDebounce") == true then
        for _, name in DEBOUNCES do
            if mine:GetAttribute(name) == true then
                mine:SetAttribute(name, false)
            end
        end
    end
    if read("NoCold") == true and mine:GetAttribute("Cold") == true then
        mine:SetAttribute("Cold", false)
    end
    if read("AlwaysSprint") == true or now < self.WantSprint then
        self:sprint(mine, now)
    elseif self.Pressed then
        self:release(mine, now)
    end
end

function Player.unwatch(self: any)
    local link = self.Link
    if link then
        self.Link = nil
        pcall(link.Disconnect, link)
    end
    self.Watched = nil
    self.Real = nil
end

function Player.watch(self: any, mine: any)
    if self.Watched == mine then
        return
    end
    self:unwatch()
    self.Watched = mine
    self.Link = mine:GetAttributeChangedSignal("Stamina"):Connect(function()
        local value = mine:GetAttribute("Stamina")
        if type(value) ~= "number" then
            return
        end
        local now = os.clock()
        if value == self.Wrote and now - (self.WroteAt or -math.huge) < 0.1 then
            return
        end
        self.Real = value
        self.RealAt = now
        if self.Read("InfStamina") == true then
            self:fill(mine)
        end
    end)
end

function Player.physics(self: any)
    local read = self.Read
    local custom = read("CustomSpeed") == true
    local infinite = read("InfStamina") == true
    local lock = read("FullSpeed") == true or infinite
    if not custom and not lock then
        return
    end
    local mine = Court.Mine
    if not mine or mine:GetAttribute("CanMove") ~= true or Court.handsOff(mine) then
        self.Boost = 0
        self.Ratio = 1
        self.PhysicsAt = nil
        return
    end
    local part, mover = Court.proxy()
    if not part or not mover then
        return
    end
    local velocity: Vector3 = mover.Velocity
    local speed = velocity.Magnitude
    if speed < 1 or Drive.active() or Drive.since(os.clock()) < 0.15 then
        self.Ratio = 1
        self.Boost = 0
        self.PhysicsAt = nil
        return
    end
    if velocity == self.Sent then
        return
    end
    local now = os.clock()
    local dt = math.clamp(now - (self.PhysicsAt or now), 0, 0.1)
    self.PhysicsAt = now
    local target = speed
    local real: number? = self.Real
    local boost = 0
    if lock and real and now - self.RealAt < 3 then
        local running = mine:GetAttribute("Sprinting") == true or (infinite and Court.sprintHeld())
        local key = if running then "Sprint" else "Walk"
        local native: { [string]: number } = self.Native
        local known = native[key]
        if real >= 85 then
            local base = mine:GetAttribute("WalkSpeed")
            local cap = (if type(base) == "number" then base else 13) + (if running then 4 else 1)
            if speed >= 5 and speed <= cap and mine:GetAttribute("HoldingG") ~= true then
                native[key] = if known then math.max(known * 0.999, speed) else speed
            end
        elseif known and mine:GetAttribute("HoldingG") ~= true and speed >= known * 0.55 then
            local share = if infinite then 0.99 else 0.95
            boost = math.clamp(known * share - speed, 0, if infinite then 6 else 3.5)
        end
    end
    local current: number = self.Boost or 0
    current += math.clamp(boost - current, -14 * dt, 7 * dt)
    self.Boost = current
    if current > 0.05 then
        target = speed + current
    end
    if custom then
        local base = mine:GetAttribute("WalkSpeed")
        if type(base) == "number" and base > 1 then
            local want = (read("WalkSpeed") or 16) / math.min(base, GAME_CAP)
            local ratio: number = self.Ratio or 1
            ratio += math.clamp(want - ratio, -3 * dt, 1.6 * dt)
            self.Ratio = ratio
            target *= ratio
        end
    end
    if math.abs(target - speed) < 0.05 then
        return
    end
    local scaled = velocity.Unit * math.min(target, LIMIT)
    mover.Velocity = scaled
    self.Sent = scaled
end

local function released(args: any): any
    local copy: any = table.clone(args)
    for index = 1, args.n or #args do
        local value = args[index]
        if type(value) == "boolean" then
            copy[index] = false
        elseif type(value) == "table" then
            local inner: any = table.clone(value)
            for key, item in inner do
                if type(item) == "boolean" then
                    inner[key] = false
                end
            end
            copy[index] = inner
        end
    end
    return copy
end

function Player.release(self: any, mine: any, now: number)
    if mine:GetAttribute("Sprinting") ~= true or self.Releases >= 4 then
        self.Pressed = false
        self.Releases = 0
        return
    end
    if now - self.LastRelease < 0.5 then
        return
    end
    if Court.sprintHeld() then
        self.Pressed = false
        self.Releases = 0
        return
    end
    self.LastRelease = now
    self.Releases += 1
    local remote = Court.input("Sprint")
    if not remote then
        return
    end
    local copied = Court.copied("Sprint")
    if type(copied) == "table" then
        local args = released(copied)
        Court.send(remote, table.unpack(args, 1, args.n or #args))
    else
        Court.send(remote, RELEASES[(self.Releases - 1) % #RELEASES + 1])
    end
end

function Player.sprint(self: any, mine: any, now: number)
    if mine:GetAttribute("Sprinting") == true then
        return
    end
    local action = Court.Action
    if (action ~= "" and action ~= "Dribbling" and action ~= nil) or mine:GetAttribute("CanMove") == false or now - self.LastSprint < 0.7 then
        return
    end
    local stamina = mine:GetAttribute("Stamina")
    if mine:GetAttribute("HoldingG") == true or (type(stamina) == "number" and stamina < 3) then
        return
    end
    local root = Court.Root
    local velocity = if root then root.AssemblyLinearVelocity else Vector3.zero
    if now >= self.WantSprint and not Court.steering(mine) and velocity.X * velocity.X + velocity.Z * velocity.Z <= 16 then
        return
    end
    self.LastSprint = now
    self.Pressed = true
    self.Releases = 0
    Court.fire("Sprint", FORMS, sprinting, nil, mine)
end

function Player.shutdown(self: any)
    self:unwatch()
    local mine = Court.mine()
    if mine and self.Pressed and not Court.sprintHeld() and mine:GetAttribute("Sprinting") == true then
        local remote = Court.input("Sprint")
        local copied = Court.copied("Sprint")
        if remote then
            if type(copied) == "table" then
                local args = released(copied)
                Court.send(remote, table.unpack(args, 1, args.n or #args))
            else
                Court.send(remote, false)
            end
        end
    end
    self.Pressed = false
end

return Player
end
modules["rimguard"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")

local RimGuard = {}
RimGuard.__index = RimGuard

local RANGE = 13
local FRONT_MIN = 2.6
local SLOPE = 0.4
local DUNK_FRONT = 1.6
local DUNK_RATE = 12
local BUSY: { [string]: boolean } = { Shooting = true, Gathering = true, Dunking = true, ContactLayup = true, ClutchLayup = true, Layup = true, Dribbling = true }

function RimGuard.new(read: (string) -> any, autoGreen: any): any
    return setmetatable({ Read = read, AutoGreen = autoGreen }, RimGuard)
end

function RimGuard.physics(self: any)
    if self.Read("RimFront") ~= true then
        return
    end
    local mine = Court.Mine
    if not mine or not Court.HasBall then
        return
    end
    local green = self.AutoGreen
    if green.Press == nil or (green.Shot and green.Shot.Fired) then
        return
    end
    local dunking = green.DunkPress == true
    local action = mine:GetAttribute("Action")
    if (type(action) == "string" and BUSY[action]) or mine:GetAttribute("CanMove") ~= true or Court.handsOff(mine) then
        return
    end
    local part, mover = Court.proxy()
    if not part or not mover then
        return
    end
    local position: Vector3 = part.Position
    local distance, rim = Court.rimDistance(position)
    if not distance or not rim or distance > RANGE then
        return
    end
    local offsetX, offsetZ = position.X - rim.Position.X, position.Z - rim.Position.Z
    local front = Court.front(rim)
    if not front then
        local length = math.sqrt(offsetX * offsetX + offsetZ * offsetZ)
        if length < 0.1 then
            return
        end
        front = Vector3.new(offsetX / length, 0, offsetZ / length)
    end
    local ahead = offsetX * front.X + offsetZ * front.Z
    if ahead <= 0 then
        return
    end
    local sideX, sideZ = offsetX - front.X * ahead, offsetZ - front.Z * ahead
    local need = if dunking then DUNK_FRONT else math.max(FRONT_MIN, math.sqrt(sideX * sideX + sideZ * sideZ) * SLOPE)
    local velocity: Vector3 = mover.Velocity
    local closing = -(velocity.X * front.X + velocity.Z * front.Z)
    local limit = math.max((ahead - need) * (if dunking then DUNK_RATE else 6), 0)
    if closing > limit then
        mover.Velocity = velocity + front * (closing - limit)
    end
end

return RimGuard
end
modules["rings"] = function(...)

local import: (string) -> any = ...
local Court: typeof(require("./court")) = import("court")
local Floor: typeof(require("./floor")) = import("floor")
local AutoBlock: typeof(require("./autoblock")) = import("autoblock")

local Rings = {}
Rings.__index = Rings

local SEGMENTS = 24
local ARC_PIECES = 12
local ARC_SEGMENTS = 96
local LINE_PIECE = 6
local LINE_TOLERANCE = 0.05
local DISC_ALPHA = 0.09
local SOLID_LINE_ALPHA = 0.6
local active: any = nil
local FILL_Z = 1
local LEVEL_EVERY = 0.1
local HOOPS_EVERY = 0.5
local STEAL = Color3.fromRGB(255, 90, 90)
local GUARD = Color3.fromRGB(90, 160, 255)
local BLOCK = Color3.fromRGB(255, 200, 70)
local SHOT = Color3.fromRGB(110, 255, 140)
local LINE = Color3.fromRGB(255, 255, 255)
local DUNK_STAND = Color3.fromRGB(110, 255, 140)
local DUNK_DRIVE = Color3.fromRGB(90, 160, 255)
local STAND_IN, STAND_OUT = 4.6, 11
local DRIVE_IN, DRIVE_OUT = 6, 13
local NEAR = 60
local EASE = 12
local LIFT = 0.05
local STACK = 0.08
local SAME_HOOP = 6

local RAYS = 360
local REACH = 60
local SPAN = 6
local SNAP_TRACE = math.cos(math.rad(2))
local SNAP_COURT = math.cos(math.rad(10))
local SNAP_GUESS = math.cos(math.rad(45))

local circleX: { number } = table.create(SEGMENTS + 1)
local circleZ: { number } = table.create(SEGMENTS + 1)
for index = 0, SEGMENTS do
    local angle = index / SEGMENTS * math.pi * 2
    circleX[index + 1] = math.cos(angle)
    circleZ[index + 1] = math.sin(angle)
end

local distinct: { any } = {}

function Rings.new(read: (string) -> any): any
    return setmetatable({ Read = read, Radius = {} :: { [string]: number }, Last = os.clock() }, Rings)
end

local fast = false
local slowProject: any = nil
local camX, camY, camZ = 0, 0, 0
local m00, m01, m02, m10, m11, m12, m20, m21, m22 = 1, 0, 0, 0, 1, 0, 0, 0, 1
local focalX, focalY, middleX, middleY = 1, 1, 0, 0
local viewW, viewH = 1e5, 1e5

local function refPoint(lx: number, ly: number, lz: number): Vector3
    return Vector3.new(camX + m00 * lx + m01 * ly + m02 * lz, camY + m10 * lx + m11 * ly + m12 * lz, camZ + m20 * lx + m21 * ly + m22 * lz)
end

local function beginView(canvas: any): boolean
    fast = false
    slowProject = canvas.project
    if not slowProject then
        return false
    end
    viewW, viewH = 1e5, 1e5
    local camera = workspace.CurrentCamera
    if not camera then
        return true
    end
    local ok = pcall(function()
        local size = camera.ViewportSize
        viewW, viewH = size.X, size.Y
        camX, camY, camZ, m00, m01, m02, m10, m11, m12, m20, m21, m22 = camera.CFrame:GetComponents()
    end)
    if not ok then
        viewW, viewH = 1e5, 1e5
        return true
    end
    local a, depthA = slowProject(refPoint(-6, -4, -20))
    local b = slowProject(refPoint(6, 4, -20))
    local c, depthC = slowProject(refPoint(3, -5, -30))
    if not (a and b and c) or type(depthA) ~= "number" or type(depthC) ~= "number" then
        return true
    end
    focalX, middleX = (b.X - a.X) / 0.6, (a.X + b.X) / 2
    focalY, middleY = (a.Y - b.Y) / 0.4, (a.Y + b.Y) / 2
    local guessX, guessY = middleX + focalX * 0.1, middleY + focalY * (5 / 30)
    fast = focalX > 0 and focalY > 0 and math.abs(depthA - 20) < 0.05 and math.abs(depthC - 30) < 0.05 and math.abs(c.X - guessX) < 0.5 and math.abs(c.Y - guessY) < 0.5
    return true
end

local function screen(x: number, y: number, z: number): (number, number, boolean)
    local sx, sy, depth = 0, 0, 0
    if fast then
        local dx, dy, dz = x - camX, y - camY, z - camZ
        depth = -(m02 * dx + m12 * dy + m22 * dz)
        if depth <= 0.5 then
            return 0, 0, false
        end
        sx, sy = middleX + focalX * (m00 * dx + m10 * dy + m20 * dz) / depth, middleY - focalY * (m01 * dx + m11 * dy + m21 * dz) / depth
    else
        local point, seen = slowProject(Vector3.new(x, y, z))
        if not point or type(seen) ~= "number" or seen <= 0.5 then
            return 0, 0, false
        end
        sx, sy = point.X, point.Y
    end
    if sx ~= sx or sy ~= sy or sx < -viewW * 2 or sx > viewW * 3 or sy < -viewH * 2 or sy > viewH * 3 then
        return 0, 0, false
    end
    return sx, sy, true
end

type Buffer = { X: { number }, Y: { number }, Ok: { boolean }, Count: number }
local function buffer(): Buffer
    return { X = table.create(SEGMENTS + 1), Y = table.create(SEGMENTS + 1), Ok = table.create(SEGMENTS + 1), Count = 0 }
end
local nearBuf, farBuf = buffer(), buffer()
local corners: { any } = table.create(SEGMENTS)

local function projectPath(into: Buffer, path: { Vector3 })
    local xs, ys, oks = into.X, into.Y, into.Ok
    local count = #path
    for index = 1, count do
        local point = path[index]
        xs[index], ys[index], oks[index] = screen(point.X, point.Y, point.Z)
    end
    into.Count = count
end

local function projectCircle(into: Buffer, x: number, y: number, z: number, radius: number)
    local xs, ys, oks = into.X, into.Y, into.Ok
    for index = 1, SEGMENTS + 1 do
        xs[index], ys[index], oks[index] = screen(x + circleX[index] * radius, y, z + circleZ[index] * radius)
    end
    into.Count = SEGMENTS + 1
end

local names: { [string]: { [string]: string } } = {}
local function named(base: string, part: string): string
    local row = names[base]
    if not row then
        row = {}
        names[base] = row
    end
    local key = row[part]
    if not key then
        key = base .. ":" .. part
        row[part] = key
    end
    return key
end

local hoopTags: { string } = {}
local function hoopTag(index: number): string
    local tag = hoopTags[index]
    if not tag then
        tag = "pb:hoop" .. index
        hoopTags[index] = tag
    end
    return tag
end

local function enter(canvas: any, key: string?, z: number?)
    local scope, layer = canvas.scope, canvas.layer
    if scope then
        scope(key)
    end
    if layer then
        layer(z)
    end
end

local function beyond(ax: number, ay: number, bx: number, by: number, cx: number, cy: number, dx: number, dy: number): boolean
    return (ax < 0 and bx < 0 and cx < 0 and dx < 0)
        or (ay < 0 and by < 0 and cy < 0 and dy < 0)
        or (ax > viewW and bx > viewW and cx > viewW and dx > viewW)
        or (ay > viewH and by > viewH and cy > viewH and dy > viewH)
end

local function fillBand(canvas: any, near: Buffer, far: Buffer, key: string, color: Color3, alpha: number)
    local quad = canvas.filledQuad
    if not quad then
        return
    end
    enter(canvas, key, FILL_Z)
    local nx, ny, nok, fx, fy, fok = near.X, near.Y, near.Ok, far.X, far.Y, far.Ok
    local lastNear: Vector2? = nil
    local lastFar: Vector2? = nil
    local previous = 0
    for index = 1, math.min(near.Count, far.Count) do
        if not (nok[index] and fok[index]) then
            previous, lastNear, lastFar = 0, nil, nil
        else
            if previous ~= 0 then
                local p = previous
                if beyond(nx[p], ny[p], nx[index], ny[index], fx[index], fy[index], fx[p], fy[p]) then
                    lastNear, lastFar = nil, nil
                else
                    local a = lastNear or Vector2.new(nx[p], ny[p])
                    local d = lastFar or Vector2.new(fx[p], fy[p])
                    local b, c = Vector2.new(nx[index], ny[index]), Vector2.new(fx[index], fy[index])
                    quad(a, b, c, d, color, alpha, 0)
                    lastNear, lastFar = b, c
                end
            end
            previous = index
        end
    end
end

local function mirror(index: number): number
    return (SEGMENTS + 1 - index) % SEGMENTS + 1
end

local function fillSlices(canvas: any, edge: Buffer, key: string, color: Color3, alpha: number)
    local quad, triangle = canvas.filledQuad, canvas.filledTriangle
    if not quad then
        return
    end
    enter(canvas, key, FILL_Z)
    local xs, ys, oks = edge.X, edge.Y, edge.Ok
    for index = 1, SEGMENTS do
        corners[index] = if oks[index] then Vector2.new(xs[index], ys[index]) else false
    end
    for index = 1, SEGMENTS // 2 do
        local a, b, c, d = corners[index], corners[index + 1], corners[mirror(index + 1)], corners[mirror(index)]
        if a and b and c and d and not beyond(a.X, a.Y, b.X, b.Y, c.X, c.Y, d.X, d.Y) then
            if index == 1 then
                if triangle then
                    triangle(a, b, c, color, alpha, 0)
                else
                    quad(a, b, c, c, color, alpha, 0)
                end
            elseif index == SEGMENTS // 2 then
                if triangle then
                    triangle(a, b, d, color, alpha, 0)
                else
                    quad(a, b, d, d, color, alpha, 0)
                end
            else
                quad(a, b, c, d, color, alpha, 0)
            end
        end
    end
end

local function ring(canvas: any, key: string, x: number, y: number, z: number, radius: number, color: Color3)
    if active then
        active:ring(key, x, y, z, radius, color, DISC_ALPHA * 1.6, SOLID_LINE_ALPHA)
        return
    end
    projectCircle(farBuf, x, y, z, radius)
    fillSlices(canvas, farBuf, named(key, "disc"), color, DISC_ALPHA)
end

local function arc(list: { Vector3 }, center: Vector3, front: Vector3, radius: number, y: number): { Vector3 }
    local fx, fz = front.X, front.Z
    for index = 0, ARC_PIECES do
        local angle = (index / ARC_PIECES - 0.5) * math.pi
        local cos, sin = math.cos(angle), math.sin(angle)
        local dx, dz = fx * cos - fz * sin, fz * cos + fx * sin
        list[index + 1] = Vector3.new(center.X + dx * radius, y, center.Z + dz * radius)
    end
    return list
end

local function band(canvas: any, key: string, near: { Vector3 }, far: { Vector3 }, color: Color3, alpha: number)
    projectPath(nearBuf, near)
    projectPath(farBuf, far)
    fillBand(canvas, nearBuf, farBuf, named(key, "fill"), color, alpha)
end

type Strip = { Near: { Vector3 }, Far: { Vector3 } }
local strips: { [any]: Strip } = setmetatable({}, { __mode = "k" }) :: any
local function stripOf(run: { Vector3 }, rimPos: Vector3): Strip
    local kept = strips[run]
    if kept then
        return kept
    end
    local count = #run
    local near: { Vector3 } = { run[1] }
    local from = 1
    while from < count do
        local reach = from + 1
        local a = run[from]
        for to = from + 2, count do
            local b = run[to]
            local dx, dz = b.X - a.X, b.Z - a.Z
            local length = math.sqrt(dx * dx + dz * dz)
            if length > LINE_PIECE then
                break
            end
            local fits = true
            if length > 0.001 then
                for middle = from + 1, to - 1 do
                    local point = run[middle]
                    if math.abs((point.X - a.X) * dz - (point.Z - a.Z) * dx) / length > LINE_TOLERANCE then
                        fits = false
                        break
                    end
                end
            end
            if not fits then
                break
            end
            reach = to
        end
        table.insert(near, run[reach])
        from = reach
    end
    local far: { Vector3 } = table.create(#near)
    for index, point in near do
        local ox, oz = point.X - rimPos.X, point.Z - rimPos.Z
        local length = math.max(math.sqrt(ox * ox + oz * oz), 0.001)
        far[index] = Vector3.new(point.X + ox / length * 0.3, point.Y, point.Z + oz / length * 0.3)
        near[index] = Vector3.new(point.X - ox / length * 0.3, point.Y, point.Z - oz / length * 0.3)
    end
    local made = { Near = near, Far = far }
    strips[run] = made
    return made
end

local floorParams = RaycastParams.new()
floorParams.RespectCanCollide = true
floorParams.FilterType = Enum.RaycastFilterType.Exclude
local nextIgnore = 0

local function floorBelow(x: number, top: number, z: number, depth: number): number?
    local now = os.clock()
    if now >= nextIgnore then
        nextIgnore = now + 1
        local ignore: { any } = {}
        for _, name in { "Characters", "Basketballs", "InvisCharacter" } do
            local folder = workspace:FindFirstChild(name)
            if folder then
                table.insert(ignore, folder)
            end
        end
        local root = Court.Root
        if root and root.Parent then
            table.insert(ignore, root.Parent)
        end
        floorParams.FilterDescendantsInstances = ignore
    end
    local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -depth, 0), floorParams)
    return if hit then hit.Position.Y else nil
end

local levelY: number? = nil
local nextLevel = 0

local function level(root: any): number
    local now = os.clock()
    if levelY and now < nextLevel then
        return levelY :: number
    end
    nextLevel = now + LEVEL_EVERY
    local position = root.Position
    local found = floorBelow(position.X, position.Y, position.Z, 16)
    if found and position.Y - found > 0.5 then
        levelY = found
    elseif not levelY then
        levelY = position.Y - 2.8
    end
    return levelY :: number
end

local function smoothWeight(x: number): number
    local t = math.clamp(x, 0, 1)
    return t * t * (3 - 2 * t)
end

local function axesOf(parts: { any }): { number }
    local list: { number } = {}
    for _, part in parts do
        local ok, frame = pcall(function(): any
            return part.CFrame
        end)
        if ok and frame then
            for _, vector in { frame.RightVector, frame.UpVector, frame.LookVector } do
                local flat = math.sqrt(vector.X * vector.X + vector.Z * vector.Z)
                if flat > 0.95 then
                    table.insert(list, vector.X / flat)
                    table.insert(list, vector.Z / flat)
                end
            end
        end
    end
    return list
end

local function snap(x: number, z: number, axes: { number }, limit: number): (number, number)
    local bestX, bestZ, best = x, z, limit
    for index = 1, #axes, 2 do
        local ax, az = axes[index], axes[index + 1]
        local dot = x * ax + z * az
        if dot > best then
            bestX, bestZ, best = ax, az, dot
        elseif -dot > best then
            bestX, bestZ, best = -ax, -az, -dot
        end
    end
    return bestX, bestZ
end

local function frontFrom(ox: { [number]: number }, oz: { [number]: number }, axes: { number }): (number?, number?)
    local sx, sz = 0, 0
    for index = 1, RAYS do
        local x = ox[index]
        if x then
            sx += x
            sz += oz[index]
        end
    end
    local length = math.sqrt(sx * sx + sz * sz)
    if length < 1 then
        return nil, nil
    end
    return snap(sx / length, sz / length, axes, SNAP_TRACE)
end

local function median(list: { number }): number?
    local count = #list
    if count == 0 then
        return nil
    end
    table.sort(list)
    if count % 2 == 1 then
        return list[(count + 1) // 2]
    end
    return (list[count // 2] + list[count // 2 + 1]) / 2
end

local function fitLine(ox: { [number]: number }, oz: { [number]: number }, depth: { [number]: number }, fx: number, fz: number): ({ number }?, { number }?)
    local sx, sz = -fz, fx
    local ahead: { [number]: number } = {}
    local across: { [number]: number } = {}
    local total = 0
    for index = 1, RAYS do
        local x = ox[index]
        if x then
            local z = oz[index]
            ahead[index] = x * fx + z * fz
            across[index] = x * sx + z * sz
            total += 1
        end
    end
    if total < 40 then
        return nil, nil
    end
    local function angleOf(a: number, b: number): number
        return math.deg(math.atan2(math.abs(b), a))
    end
    local function corners(ca: number, cb: number): (number?, { number })
        local left: { number } = {}
        local right: { number } = {}
        local thick: { number } = {}
        for index = 1, RAYS do
            local a = ahead[index]
            if a then
                local b = across[index] - cb
                local angle = angleOf(a - ca, b)
                if angle >= 80 and angle <= 100 then
                    table.insert(if b < 0 then left else right, math.abs(b))
                    if depth[index] then
                        table.insert(thick, depth[index])
                    end
                end
            end
        end
        local function straight(list: { number }): number?
            local middle = median(list)
            if not middle then
                return nil
            end
            local close = 0
            for _, value in list do
                if math.abs(value - middle) <= 0.25 then
                    close += 1
                end
            end
            return if close >= #list * 0.6 then middle else nil
        end
        local l, r = straight(left), straight(right)
        local c = if l and r then (l + r) / 2 else l or r
        return c, thick
    end
    local corner = corners(0, 0)
    local round: { [number]: number } = {}
    for index = 1, RAYS do
        local a = ahead[index]
        if a then
            local b = across[index]
            if a > 0.5 and angleOf(a, b) <= 90 and (not corner or math.abs(b) < corner - 0.75) then
                round[index] = math.sqrt(a * a + b * b)
            end
        end
    end
    local tips: { number } = {}
    for index = 1, RAYS do
        local away = round[index]
        if away then
            local top = true
            for step = -2, 2 do
                local other = round[(index + step - 1) % RAYS + 1]
                if step ~= 0 and (not other or other > away + 1e-4) then
                    top = false
                    break
                end
            end
            if top then
                table.insert(tips, index)
            end
        end
    end
    local ca, cb, radius = 0, 0, 0
    local fitted = false
    if #tips >= 5 then
        local sxx, sxy, syy, sx1, sy1, n, rx, ry, r1 = 0, 0, 0, 0, 0, 0, 0, 0, 0
        for _, index in tips do
            local x, y = ahead[index], across[index]
            local w = x * x + y * y
            sxx += x * x
            sxy += x * y
            syy += y * y
            sx1 += x
            sy1 += y
            n += 1
            rx -= x * w
            ry -= y * w
            r1 -= w
        end
        local det = sxx * (syy * n - sy1 * sy1) - sxy * (sxy * n - sy1 * sx1) + sx1 * (sxy * sy1 - syy * sx1)
        if math.abs(det) > 1e-6 then
            local d = (rx * (syy * n - sy1 * sy1) - sxy * (ry * n - sy1 * r1) + sx1 * (ry * sy1 - syy * r1)) / det
            local e = (sxx * (ry * n - sy1 * r1) - rx * (sxy * n - sy1 * sx1) + sx1 * (sxy * r1 - ry * sx1)) / det
            local f = (sxx * (syy * r1 - ry * sy1) - sxy * (sxy * r1 - ry * sx1) + rx * (sxy * sy1 - syy * sx1)) / det
            local midA, midB = -d / 2, -e / 2
            local square = midA * midA + midB * midB - f
            if square > 16 and midA * midA + midB * midB < 9 then
                local r = math.sqrt(square)
                local spread = 0
                for _, index in tips do
                    local a, b = ahead[index] - midA, across[index] - midB
                    spread += (math.sqrt(a * a + b * b) - r) ^ 2
                end
                if math.sqrt(spread / #tips) < 0.5 then
                    ca, cb, radius, fitted = midA, midB, r, true
                end
            end
        end
    end
    if not fitted then
        for _, away in round do
            radius = math.max(radius, away)
        end
    end
    if radius < 4 then
        return nil, nil
    end
    local roundThick: { number } = {}
    for _, index in tips do
        if depth[index] then
            table.insert(roundThick, depth[index])
        end
    end
    local side, sideThick = corners(ca, cb)
    local roundHalf = math.min(median(roundThick) or 0, 3) / 2
    local sideHalf = math.min(median(sideThick) or 0, 3) / 2
    local widest = 0
    local ends: { number } = {}
    local endAngle = 0
    for _, sign in { -1, 1 } do
        local first, second = math.huge, math.huge
        for index = 1, RAYS do
            local a0 = ahead[index]
            if a0 then
                local a, b = a0 - ca, (across[index] - cb) * sign
                local angle = angleOf(a, b)
                widest = math.max(widest, angle)
                if side and b > 0 and angle >= 60 and b >= side - 0.75 then
                    endAngle = math.max(endAngle, angle)
                    if a < first then
                        first, second = a, first
                    elseif a < second then
                        second = a
                    end
                end
            end
        end
        if first < math.huge then
            table.insert(ends, if second < math.huge then first - math.min(second - first, 1) / 2 else first)
        end
    end
    local baseline: number? = nil
    if #ends > 0 then
        baseline = (ends[1] + (ends[2] or ends[1])) / 2
    end
    local good, counted = 0, 0
    for index = 1, RAYS do
        local a0 = ahead[index]
        if a0 then
            local a, b = a0 - ca, math.abs(across[index] - cb)
            if a >= (baseline or 0) - 0.5 and (not baseline or angleOf(a, b) <= endAngle + 0.5) then
                counted += 1
                local miss = math.abs(math.sqrt(a * a + b * b) - radius)
                if side then
                    miss = math.min(miss, math.abs(b - side))
                end
                if miss <= 2.5 then
                    good += 1
                end
            end
        end
    end
    if counted < 40 or good < counted * 0.85 then
        return nil, nil
    end
    local r = radius + roundHalf
    local listA: { number } = {}
    local listB: { number } = {}
    local function put(a: number, b: number)
        table.insert(listA, ca + a)
        table.insert(listB, cb + b)
    end
    local reach = math.rad(math.min(widest, 90))
    local c: number? = nil
    if side and baseline then
        c = side + sideHalf
        if side >= radius - 0.3 then
            c = r
        end
    end
    local turn, joint = reach, 0
    if c then
        turn = if c < r then math.asin(c / r) else math.pi / 2
        joint = if c < r then math.sqrt(r * r - c * c) else 0
    end
    local straight = c ~= nil and (baseline :: number) < joint - 0.25
    if straight then
        for step = 0, 7 do
            put(baseline :: number + (joint - (baseline :: number)) * step / 8, -(c :: number))
        end
    end
    local count = math.max(16, math.floor(ARC_SEGMENTS * turn / (math.pi / 2) + 0.5))
    for step = 0, count do
        local angle = -turn + 2 * turn * step / count
        put(r * math.cos(angle), r * math.sin(angle))
    end
    if straight then
        for step = 1, 8 do
            put(joint + ((baseline :: number) - joint) * step / 8, c :: number)
        end
    end
    return listA, listB
end

local function rawLine(ox: { [number]: number }, oz: { [number]: number }, origin: Vector3, y: number): { { Vector3 } }
    local radius = 0
    for index = 1, RAYS do
        local x = ox[index]
        if x then
            radius = math.max(radius, math.sqrt(x * x + oz[index] ^ 2))
        end
    end
    local runs: { { Vector3 } } = {}
    local run: { Vector3 }? = nil
    local first: Vector3? = nil
    local last: Vector3? = nil
    for index = 1, RAYS do
        local x = ox[index]
        if x then
            local z = oz[index]
            local away = math.sqrt(x * x + z * z)
            if away > 0.01 then
                local goal = away + (radius - away) * smoothWeight((away - (radius - 2)) / 1.5)
                x, z = x / away * goal, z / away * goal
            end
            local point = Vector3.new(origin.X + x, y, origin.Z + z)
            if run and last and (point - last).Magnitude > 12 then
                run = nil
            end
            local open: { Vector3 } = run or {}
            if not run then
                run = open
                table.insert(runs, open)
            end
            table.insert(open, point)
            if index == 1 then
                first = point
            end
            last = point
        else
            run = nil
            last = nil
        end
    end
    if run and first and last and (first - last).Magnitude <= 12 then
        table.insert(run :: { Vector3 }, first)
    end
    return runs
end

type Survey = { Runs: { { Vector3 } }, Front: Vector3?, Fitted: boolean, Floor: number? }

local function survey(rim: any, folder: any, fallbackY: number): Survey?
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { folder }
    local origin = rim.Position
    local hits: { [number]: any } = {}
    local counts: { [any]: number } = {}
    for index = 1, RAYS do
        local angle = (index - 1) / RAYS * math.pi * 2
        local hit = workspace:Raycast(origin, Vector3.new(math.cos(angle), 0, math.sin(angle)) * REACH, params)
        if hit then
            hits[index] = hit
            counts[hit.Instance] = (counts[hit.Instance] or 0) + 1
        end
    end
    local wall: any = nil
    local most = 0
    for part, count in counts do
        if count > most then
            wall, most = part, count
        end
    end
    if not wall then
        return nil
    end
    local furthest = 0
    for _, hit in hits do
        if hit.Instance == wall then
            furthest = math.max(furthest, hit.Distance)
        end
    end
    local ox: { [number]: number } = {}
    local oz: { [number]: number } = {}
    local depth: { [number]: number } = {}
    for index = 1, RAYS do
        local hit = hits[index]
        if hit and hit.Distance <= furthest + 2 then
            local position = hit.Position
            ox[index] = position.X - origin.X
            oz[index] = position.Z - origin.Z
            local angle = (index - 1) / RAYS * math.pi * 2
            local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
            local back = workspace:Raycast(position + direction * SPAN, direction * -SPAN, params)
            if back and back.Instance == hit.Instance then
                local thick = SPAN - back.Distance
                if thick > 0.02 and thick < SPAN - 0.1 then
                    depth[index] = thick
                end
            end
        end
    end
    local fx, fz = frontFrom(ox, oz, axesOf({ wall, rim }))
    local front = if fx and fz then Vector3.new(fx, 0, fz) else nil
    local floor: number? = nil
    if front then
        local spot = origin + front * 6
        local found = floorBelow(spot.X, origin.Y, spot.Z, 30)
        if found and origin.Y - found > 3 then
            floor = found
        end
    end
    local y = (floor or fallbackY) + LIFT
    local listA, listB = nil, nil
    if fx and fz then
        listA, listB = fitLine(ox, oz, depth, fx, fz)
    end
    if listA and listB and front then
        local side = Vector3.new(-front.Z, 0, front.X)
        local path: { Vector3 } = table.create(#listA)
        for index, a in listA do
            local offset = front * a + side * listB[index]
            path[index] = Vector3.new(origin.X + offset.X, y, origin.Z + offset.Z)
        end
        return { Runs = { path }, Front = front, Fitted = true, Floor = floor }
    end
    return { Runs = rawLine(ox, oz, origin, y), Front = front, Fitted = false, Floor = floor }
end

local surveys: { [any]: Survey } = setmetatable({}, { __mode = "k" }) :: any
local nextSurvey: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local surveyWait: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any

local zoneFolder: any = nil
local nextZoneScan = 0
local nextDeepScan = 0

local function zones(): any?
    if zoneFolder and zoneFolder:IsDescendantOf(workspace) then
        return zoneFolder
    end
    zoneFolder = nil
    if os.clock() < nextZoneScan then
        return nil
    end
    nextZoneScan = os.clock() + 1
    local assets = workspace:FindFirstChild("Assets")
    local functionals = if assets then assets:FindFirstChild("Functionals") else nil
    local area = if functionals then functionals:FindFirstChild("Zones") else nil
    zoneFolder = if area then area:FindFirstChild("ThreePoint") else nil
    if not zoneFolder and os.clock() >= nextDeepScan then
        nextDeepScan = os.clock() + 5
        zoneFolder = workspace:FindFirstChild("ThreePoint", true)
    end
    return zoneFolder
end

local function surveyOf(rim: any, fallbackY: number): Survey?
    local known = surveys[rim]
    if known then
        return known
    end
    local now = os.clock()
    if now < (nextSurvey[rim] or 0) then
        return nil
    end
    nextSurvey[rim] = now + 1
    local folder = zones()
    if not folder then
        return nil
    end
    local ok, result = pcall(survey, rim, folder, fallbackY)
    if ok and result and #result.Runs > 0 then
        surveys[rim] = result
        return result
    end
    local wait = math.min((surveyWait[rim] or 1) * 2, 30)
    surveyWait[rim] = wait
    nextSurvey[rim] = now + wait
    return nil
end

local nextHoops = 0
local function hoops(): { any }
    local now = os.clock()
    if now < nextHoops then
        return distinct
    end
    nextHoops = now + HOOPS_EVERY
    table.clear(distinct)
    for _, rim in Court.rims() do
        if rim.Parent then
            local position = rim.Position
            local copy = false
            for _, kept in distinct do
                local other = kept.Position
                local dx, dz = position.X - other.X, position.Z - other.Z
                if dx * dx + dz * dz < SAME_HOOP * SAME_HOOP then
                    copy = true
                    break
                end
            end
            if not copy then
                table.insert(distinct, rim)
            end
        end
    end
    return distinct
end

local chosen: { [any]: Vector3 } = setmetatable({}, { __mode = "k" }) :: any
local chosenBy: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
local function frontOf(rim: any, root: any, surveyed: Survey?): Vector3?
    local source: any = surveyed or false
    local kept = chosen[rim]
    if kept and chosenBy[rim] == source then
        return kept
    end
    local found: Vector3? = nil
    if surveyed and surveyed.Fitted then
        found = surveyed.Front
    end
    if not found then
        local known = Court.front(rim)
        if known then
            local x, z = snap(known.X, known.Z, axesOf({ rim }), SNAP_COURT)
            found = Vector3.new(x, 0, z)
        end
    end
    if not found and surveyed then
        found = surveyed.Front
    end
    if not found and kept then
        found = kept
    elseif not found then
        local toward = Vector3.new(root.Position.X - rim.Position.X, 0, root.Position.Z - rim.Position.Z)
        if toward.Magnitude < 1 then
            return nil
        end
        local unit = toward.Unit
        local x, z = snap(unit.X, unit.Z, axesOf({ rim }), SNAP_GUESS)
        found = Vector3.new(x, 0, z)
    end
    chosen[rim] = found :: Vector3
    chosenBy[rim] = source
    return found
end

local rimFloor: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local nextRimFloor: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local function floorAt(rim: any, front: Vector3, surveyed: Survey?, fallback: number): number
    if surveyed and surveyed.Floor then
        return surveyed.Floor
    end
    local known = rimFloor[rim]
    if known then
        return known
    end
    local now = os.clock()
    if now >= (nextRimFloor[rim] or 0) then
        nextRimFloor[rim] = now + 1
        local origin = rim.Position
        local spot = origin + front * 6
        local found = floorBelow(spot.X, origin.Y, spot.Z, 30)
        if found and origin.Y - found > 3 then
            rimFloor[rim] = found
            return found
        end
    end
    return fallback
end

type Shapes = { Front: Vector3, Y: number, StandIn: { Vector3 }, StandOut: { Vector3 }, DriveIn: { Vector3 }, DriveOut: { Vector3 }, Shot: { Vector3 }, ShotIn: { Vector3 }, ShotRadius: number }
local shapes: { [any]: Shapes } = setmetatable({}, { __mode = "k" }) :: any
local function shapesOf(rim: any, front: Vector3, y: number): Shapes
    local kept = shapes[rim]
    if kept and kept.Front == front and math.abs(kept.Y - y) < 0.01 then
        return kept
    end
    local made: Shapes = kept or {
        Front = front,
        Y = y,
        StandIn = table.create(ARC_PIECES + 1),
        StandOut = table.create(ARC_PIECES + 1),
        DriveIn = table.create(ARC_PIECES + 1),
        DriveOut = table.create(ARC_PIECES + 1),
        Shot = table.create(ARC_PIECES + 1),
        ShotIn = table.create(ARC_PIECES + 1),
        ShotRadius = -1,
    }
    local center = rim.Position
    made.Front, made.Y, made.ShotRadius = front, y, -1
    arc(made.StandIn, center, front, STAND_IN, y)
    arc(made.StandOut, center, front, STAND_OUT, y)
    arc(made.DriveIn, center, front, DRIVE_IN, y)
    arc(made.DriveOut, center, front, DRIVE_OUT, y)
    shapes[rim] = made
    return made
end

function Rings.tint(self: any, flag: string, fallback: Color3): Color3
    local color: any = self.Read(flag)
    local kind = typeof(color)
    return if kind == "Color3" then color else fallback
end

function Rings.radius(self: any, key: string, goal: number, dt: number): number
    local current = self.Radius[key]
    if not current then
        current = goal
    else
        current += (goal - current) * (1 - math.exp(-EASE * dt))
        if math.abs(goal - current) < 0.001 then
            current = goal
        end
    end
    self.Radius[key] = current
    return current
end

function Rings.draw(self: any, canvas: any)
    local now = os.clock()
    local dt = math.clamp(now - self.Last, 0, 0.1)
    self.Last = now
    local read = self.Read
    local viz = read("RangeViz") == true
    local shot = read("ShotRangeViz") == true
    local line = read("ThreePointLine") == true
    local dunk = read("DunkZones") == true
    local root = Court.Root
    local idle = (not viz and not shot and not line and not dunk) or not root or root.Parent == nil
    local solid = self.Floor
    if solid == nil then
        if idle then
            return
        end
        solid = Floor.new() or false
        self.Floor = solid
    end
    if solid then
        if idle then
            solid:start()
            solid:finish()
            self.IdleFrames = (self.IdleFrames or 0) + 1
            if self.IdleFrames > 30 then
                self.IdleFrames = 0
                self:clear()
            end
            return
        end
        self.IdleFrames = 0
        solid:start()
        active = solid
        local ok, problem = pcall(self.paint, self, nil, root, read, dt, viz, shot, line, dunk)
        active = nil
        solid:finish()
        if not ok then
            error(problem, 0)
        end
        return
    end
    if not canvas or idle then
        return
    end
    if not beginView(canvas) then
        return
    end
    local ok, problem = pcall(self.paint, self, canvas, root, read, dt, viz, shot, line, dunk)
    enter(canvas, nil, nil)
    if not ok then
        error(problem, 0)
    end
end

function Rings.clear(self: any)
    local solid = self.Floor
    if solid then
        solid:clear()
    end
    self.Floor = nil
end

function Rings.paint(self: any, canvas: any, root: any, read: (string) -> any, dt: number, viz: boolean, shot: boolean, line: boolean, dunk: boolean)
    local position = root.Position
    local floor = level(root)
    if line or dunk or shot then
        local lineColor = self:tint("ShotColor", LINE)
        local shotColor = self:tint("ShotColor", SHOT)
        local shotRadius = if shot then self:radius("Shoot", read("ShootRange") or 24, dt) else 0
        for index, rim in hoops() do
            local tag = hoopTag(index)
            local surveyed = surveyOf(rim, floor)
            if line and surveyed then
                local key = named(tag, "line")
                local rimPos = rim.Position
                for number, run in surveyed.Runs do
                    local strip = stripOf(run, rimPos)
                    if active then
                        active:strip(named(key, "strip" .. number), strip.Near, strip.Far, lineColor, SOLID_LINE_ALPHA)
                    else
                        projectPath(nearBuf, strip.Near)
                        projectPath(farBuf, strip.Far)
                        fillBand(canvas, nearBuf, farBuf, named(key, "strip" .. number), lineColor, 0.4)
                    end
                end
            end
            if dunk or shot then
                local center = rim.Position
                local dx, dz = center.X - position.X, center.Z - position.Z
                local front = if dx * dx + dz * dz < NEAR * NEAR then frontOf(rim, root, surveyed) else nil
                if front then
                    local made = shapesOf(rim, front, floorAt(rim, front, surveyed, floor) + LIFT)
                    if dunk then
                        if active then
                            active:zone(named(tag, "drive"), center, front, DRIVE_IN, DRIVE_OUT, made.Y, DUNK_DRIVE, DISC_ALPHA * 1.6, SOLID_LINE_ALPHA)
                            active:zone(named(tag, "stand"), center, front, STAND_IN, STAND_OUT, made.Y + STACK, DUNK_STAND, DISC_ALPHA * 1.6, SOLID_LINE_ALPHA)
                        else
                            band(canvas, named(tag, "drive"), made.DriveIn, made.DriveOut, DUNK_DRIVE, 0.07)
                            band(canvas, named(tag, "stand"), made.StandIn, made.StandOut, DUNK_STAND, 0.12)
                        end
                    end
                    if shot then
                        if active then
                            active:zone(named(tag, "shot"), center, front, math.max(shotRadius - 3, 0), shotRadius, made.Y + STACK * 2, shotColor, DISC_ALPHA * 1.6, SOLID_LINE_ALPHA)
                        else
                            if math.abs(made.ShotRadius - shotRadius) > 0.001 then
                                made.ShotRadius = shotRadius
                                arc(made.Shot, center, front, shotRadius, made.Y)
                                arc(made.ShotIn, center, front, math.max(shotRadius - 3, 0), made.Y)
                            end
                            band(canvas, named(tag, "shot"), made.ShotIn, made.Shot, shotColor, 0.09)
                        end
                    end
                end
            end
        end
    end
    if viz then
        local x, y, z = position.X, floor + LIFT, position.Z
        if read("AutoSteal") == true then
            ring(canvas, "pb:steal", x, y, z,self:radius("Steal", read("StealRange") or 8, dt), self:tint("StealColor", STEAL))
        end
        if read("AutoGuard") == true then
            ring(canvas, "pb:guard", x, y + STACK, z,self:radius("Guard", read("GuardRange") or 16, dt), self:tint("GuardColor", GUARD))
        end
        if read("AutoBlock") == true then
            ring(canvas, "pb:block", x, y + STACK * 2, z,self:radius("Block", AutoBlock.reach(), dt), self:tint("BlockColor", BLOCK))
        end
    end
end

return Rings
end
modules["servers"] = function(...)

local import: (string) -> any = ...
local Env: typeof(require("./env")) = import("env")

local httpService = game:GetService("HttpService")
local teleportService = game:GetService("TeleportService")
local players = game:GetService("Players")

local FILE = "oklo scripts/practicalbasketball/servers.json"
local FORGET = 900
local TRIES = 4
local WAIT = 12

local Servers = {}

local busy = false

local function fetch(url: string): (number, string?)
    local send: any = request or http_request
    if type(send) == "function" then
        local ok, response = pcall(send, { Url = url, Method = "GET" })
        if ok and type(response) == "table" then
            return tonumber(response.StatusCode) or 0, response.Body
        end
    end
    local ok, body = pcall(function(): string
        return (game :: any):HttpGet(url)
    end)
    if ok then
        return 200, body
    end
    return 0, nil
end

local function visited(): { [string]: number }
    local ok, saved = pcall(Env.readJson, FILE)
    local out: { [string]: number } = {}
    if ok and type(saved) == "table" then
        local now = os.time()
        for id, at in saved do
            if type(id) == "string" and type(at) == "number" and now - at < FORGET then
                out[id] = at
            end
        end
    end
    return out
end

local function run(notify: (string) -> ())
    if #players:GetPlayers() <= 1 then
        notify("You are already alone in this server")
        return
    end
    notify("Looking for a dead server")
    local status, body = fetch("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100")
    if status == 429 then
        notify("Roblox is limiting server lookups, try again in a minute")
        return
    end
    local data: any = nil
    if status == 200 and body then
        local ok, decoded = pcall(function(): any
            return httpService:JSONDecode(body :: string)
        end)
        data = if ok then decoded else nil
    end
    if type(data) ~= "table" or type(data.data) ~= "table" then
        notify("Could not get the server list")
        return
    end
    local seen = visited()
    local found: { any } = {}
    for _, entry in data.data do
        if type(entry) == "table" and type(entry.id) == "string" and type(entry.playing) == "number" and entry.id ~= game.JobId and not seen[entry.id] then
            table.insert(found, entry)
        end
    end
    if #found == 0 then
        notify("No other public server was found here")
        return
    end
    table.sort(found, function(a: any, b: any): boolean
        return a.playing < b.playing
    end)
    if found[1].playing >= #players:GetPlayers() then
        notify("You are already in one of the emptiest servers")
        return
    end
    seen[game.JobId] = os.time()
    for index = 1, math.min(#found, TRIES) do
        local entry = found[index]
        seen[entry.id] = os.time()
        pcall(Env.writeJson, FILE, seen)
        notify("Joining a server with " .. tostring(entry.playing) .. (if entry.playing == 1 then " player" else " players"))
        local failed = false
        local link = teleportService.TeleportInitFailed:Connect(function(who: Player)
            if who == players.LocalPlayer then
                failed = true
            end
        end)
        local sent = pcall(function()
            teleportService:TeleportToPlaceInstance(game.PlaceId, entry.id, players.LocalPlayer)
        end)
        local started = os.clock()
        while sent and not failed and os.clock() - started < WAIT do
            task.wait(0.2)
        end
        link:Disconnect()
        if sent and not failed then
            return
        end
        task.wait(1)
    end
    notify("Could not join a dead server, try again")
end

function Servers.join(notify: (string) -> ())
    if busy then
        return
    end
    busy = true
    task.spawn(function()
        if not pcall(run, notify) then
            notify("Could not look for a server")
        end
        busy = false
    end)
end

return Servers
end
modules["stats"] = function(...)

local import: (string) -> any = ...
local Aero: typeof(require("./aero")) = import("aero")

local Stats = {}
Stats.__index = Stats

type Map = { [string]: any }

local players: any = game:GetService("Players")

local MAX = 99
local EVERY = 0.25
local FIELDS = {
    { Flag = "MaxAcceleration", Group = "Physicals", Stat = "Acceleration" },
    { Flag = "MaxBallHandle", Group = "Playmaking", Stat = "BallHandle" },
    { Flag = "MaxLateral", Group = "Defense", Stat = "LateralSpeed" },
}

function Stats.new(read: (string) -> any): any
    return setmetatable({
        Read = read,
        Saved = {} :: { [string]: Map },
        Controller = nil :: any,
        At = -math.huge,
    }, Stats)
end

function Stats.controller(self: any): any
    local controller: any = self.Controller
    if type(controller) == "table" then
        return controller
    end
    local player = players.LocalPlayer
    local scripts = if player then player:FindFirstChild("PlayerScripts") else nil
    local root = if scripts then scripts:FindFirstChild("Aero") else nil
    local folder = if root then root:FindFirstChild("Controllers") else nil
    local module = if folder then folder:FindFirstChild("Player") else nil
    if not module or not module:IsA("ModuleScript") then
        return nil
    end
    local ok, value = Aero.load(module)
    if ok and type(value) == "table" then
        self.Controller = value
        return value
    end
    return nil
end

function Stats.attributes(self: any): Map?
    local controller = self:controller()
    if not controller then
        return nil
    end
    local data: any = controller.SlotData
    local attributes: any = if type(data) == "table" then data.Attributes else nil
    return if type(attributes) == "table" then attributes else nil
end

function Stats.restore(self: any, field: Map)
    local saved: Map? = self.Saved[field.Flag]
    if not saved then
        return
    end
    self.Saved[field.Flag] = nil
    local group: any = saved.Group
    if type(group) == "table" and group[field.Stat] == MAX then
        group[field.Stat] = saved.Value
    end
end

function Stats.apply(self: any, field: Map, attributes: Map)
    local group: any = attributes[field.Group]
    if type(group) ~= "table" then
        return
    end
    local current: any = group[field.Stat]
    if type(current) ~= "number" then
        return
    end
    local saved: Map? = self.Saved[field.Flag]
    if saved and saved.Group ~= group then
        self:restore(field)
        saved = nil
    end
    if current ~= MAX then
        if saved then
            saved.Value = current
        else
            self.Saved[field.Flag] = { Group = group, Value = current }
        end
        group[field.Stat] = MAX
    end
end

function Stats.step(self: any, now: number)
    if now - self.At < EVERY then
        return
    end
    self.At = now
    local read = self.Read
    local on = read("MaxStats") == true
    local attributes = if on then self:attributes() else nil
    for _, field in FIELDS do
        if attributes and read(field.Flag) == true then
            self:apply(field, attributes)
        else
            self:restore(field)
        end
    end
end

function Stats.shutdown(self: any)
    for _, field in FIELDS do
        self:restore(field)
    end
end

return Stats
end
local UI_URL = "https://raw.githubusercontent.com/okdude42/main-scripts/main/oklo-uilib/OkloUI.luau"
local Loader = (...) or { teleport = function() end }

local function fetch(url)
    for attempt = 1, 3 do
        local stop = false
        for _, pick in { function() return request end, function() return http_request end, function() return syn.request end, function() return http.request end, function() return fluxus.request end } do
            local picked, send = pcall(pick)
            if picked and type(send) == "function" then
                local ok, response = pcall(send, { Url = url, Method = "GET" })
                if ok and type(response) == "table" then
                    local code = tonumber(response.StatusCode)
                    if response.Success ~= false and type(response.Body) == "string" and response.Body ~= "" and (code or 200) < 400 then
                        return response.Body
                    end
                    if code == 429 or code == 403 then
                        stop = true
                    end
                    if code and code >= 100 then
                        break
                    end
                end
            end
        end
        local got, body = pcall(function()
            return game:HttpGet(url)
        end)
        if not got and (string.find(tostring(body), "valid member", 1, true) or string.find(tostring(body), "nil value", 1, true)) then
            got, body = pcall(function()
                return game:HttpGetAsync(url)
            end)
        end
        if got and type(body) == "string" and body ~= "" then
            return body
        end
        if stop then
            return nil
        end
        if attempt < 3 then
            task.wait(attempt)
        end
    end
    return nil
end

local function globals()
    local ok, env = pcall(getgenv)
    return if ok and type(env) == "table" then env else _G
end

local function loadUi()
    local env = globals()
    local source = env.__OkloUiPrefetch
    if type(source) ~= "string" or not string.find(source, "copyConfigCode", 1, true) then
        source = fetch(UI_URL) or (if type(source) == "string" then source else nil)
    end
    env.__OkloUiPrefetch = nil
    if not source then
        error("could not download the ui lib from github", 0)
    end
    local chunk, problem = loadstring(source, "OkloUI")
    if not chunk then
        error("could not compile the ui lib: " .. tostring(problem), 0)
    end
    return chunk()
end

local OkloUI = loadUi()

local function launch()
    table.clear(loaded)
    loaded.ui = OkloUI
    return import("main")(OkloUI, launch, Loader)
end

return launch()

