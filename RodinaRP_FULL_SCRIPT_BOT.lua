script_name('RodinaBot')
script_author('you')
script_version('1.0')

local imgui    = require 'mimgui'
local encoding = require 'encoding'
local memory   = require 'memory'
local ffi      = require 'ffi'
local okV, vkeys = pcall(require, 'vkeys')
local sampev   = require 'lib.samp.events'
local okE, effil = pcall(require, 'effil')
local okR = pcall(require, 'requests')
local HAVE_TG = okE and okR

encoding.default = 'CP1251'
local U8RAW = encoding.UTF8
local U8C, U8N = {}, 0
local u8 = setmetatable({
    decode = function(_, t) return U8RAW:decode(t) end,
    encode = function(_, t) return U8RAW:encode(t) end,
}, { __call = function(_, t)
    if type(t) ~= 'string' then return U8RAW(t) end
    local r = U8C[t]
    if r then return r end
    r = U8RAW(t)
    if U8N > 1500 then U8C, U8N = {}, 0 end      -- ограничение кэша: динамические строки не копятся бесконечно
    U8C[t] = r; U8N = U8N + 1
    return r
end })

pcall(ffi.cdef, [[
    void __stdcall mouse_event(unsigned long dwFlags, unsigned long dx, unsigned long dy, unsigned long dwData, uintptr_t dwExtraInfo);
    void __stdcall keybd_event(unsigned char bVk, unsigned char bScan, unsigned long dwFlags, uintptr_t dwExtraInfo);
    unsigned int __stdcall MapVirtualKeyA(unsigned int code, unsigned int mapType);
]])
local user32 = ffi.load('user32')
pcall(ffi.cdef, 'void* __stdcall GetForegroundWindow(void);')
pcall(ffi.cdef, 'unsigned long __stdcall GetWindowThreadProcessId(void* hWnd, unsigned long* pid);')
pcall(ffi.cdef, 'unsigned long __stdcall GetCurrentProcessId(void);')
pcall(ffi.cdef, 'int __stdcall PostMessageA(void* hWnd, unsigned int Msg, uintptr_t wParam, uintptr_t lParam);')
pcall(ffi.cdef, [[
    typedef struct { long x; long y; } RB_POINT;
    int __stdcall GetCursorPos(RB_POINT* p);
    int __stdcall SetCursorPos(int x, int y);
    int __stdcall ClientToScreen(void* hWnd, RB_POINT* p);
    int __stdcall ScreenToClient(void* hWnd, RB_POINT* p);
]])

-- ===== Пути / константы =====
local DIR  = getWorkingDirectory() .. '\\config'
local CFG  = DIR .. '\\rodinabot.json'
local CFGDIR = DIR .. '\\RodinaBot'
local CAM_H = 0xB6F258

local E = {
    chart = '\240\159\147\138', play = '\226\150\182', stop = '\226\143\185',
    shield = '\240\159\155\161', warn = '\226\154\160', pen = '\226\156\143',
    ok = '\226\156\133', pin = '\240\159\147\141', tea = '\240\159\141\181',
    leaf = '\240\159\140\191', pick = '\226\155\143', gem = '\240\159\146\142',
}
local NAME = { f = 'Ферма', m = 'Шахта' }
local RES = {
    f = { { 'flax', 'Лён' }, { 'cotton', 'Хлопок' }, { 'coal', 'Уголь' }, { 'rare', 'Редкая ткань' } },
    m = { { 'stone', 'Камень' }, { 'metal', 'Металл' }, { 'bronze', 'Бронза' }, { 'silver', 'Серебро' }, { 'gold', 'Золото' } },
}
local ITEMS = {
    { 'Лён', 'f', 'flax' }, { 'Лен', 'f', 'flax' }, { 'Хлопок', 'f', 'cotton' },
    { 'едкой ткан', 'f', 'rare' }, { 'едкая ткан', 'f', 'rare' }, { 'Уголь', 'f', 'coal' }, { 'уголь', 'f', 'coal' },
    { 'Камен', 'm', 'stone' }, { 'Металл', 'm', 'metal' }, { 'Бронз', 'm', 'bronze' },
    { 'Серебр', 'm', 'silver' }, { 'Золот', 'm', 'gold' },
}

-- ===== Встроенные настройки по умолчанию (из стокового конфига). Используются при первом запуске и кнопкой «Сбросить настройки» =====
-- Цвета интерфейса, токен Telegram, данные чая/осколков сюда не входят.
local DEFAULT_SETTINGS = {
    g = {
        run = true, rot = 0.10, startWait = 50, delayHit = 0,
        tg = true, anti = true, pause = true, onlyMe = false,
        eat = false, eatBelow = 30, invHunger = false, stopChips = true, eatEvery = 10,
        tea = false, teaMin = 180,
        shSteer = false, shRadius = 30.0, shDelay = 0, shDead = 6.0, shLook = 4.0,
        shNitro = false, shNitroKey = 0, shNitroSpd = 400.0, shCharge = false,
    },
    f = {
        flax = true, cotton = true, pick = 1.0, clickInt = 70, clickJit = 30, gameTime = 10000,
        startChk = true, startSec = 2.0, skin = false, mnCd = 365, mnX = 1378, mnY = 666,
        mnOpen = 700, mnEsc = false, occR = 3.0,
    },
    m = {
        pick = 1.4, seeDelay = 0.5, useAlt = false, clickInt = 450, clickJit = 50, gameTime = 12000,
        maxRepeat = 1, wander = true, wanderR = 10.0, waitMin = 2, waitMax = 6, avoid = true, jump = true,
        occR = 2.5, zoneR = 3.0, startChk = true, startSec = 5.0,
    },
}
-- точки карты шахты из стокового конфига: подставляются только если конфига ещё нет (при сбросе пользовательские точки не трогаются)
local DEFAULT_MAP = {
    stairs = {
        { -792.68933105469, -481.65676879883, -75.616485595703, -801.78076171875, -480.13305664063, -70.157775878906 },
        { -802.90386962891, -488.25717163086, -76.265762329102, -801.73278808594, -481.14761352539, -70.914443969727 },
        { -797.8056640625, -484.33258056641, -76.020683288574, -801.32281494141, -481.74786376953, -71.524612426758 },
    },
    zones = {
        { -814.56420898438, -531.00494384766, -66.296760559082 }, { -767.36566162109, -525.65771484375, -67.01407623291 },
        { -801.40747070313, -476.60629272461, -67.273582458496 }, { -780.79425048828, -471.5634765625, -69.984924316406 },
        { -790.54345703125, -468.59320068359, -70.915168762207 },
    },
    chs = {
        { -815.54321289063, -531.15612792969, -66.491714477539 }, { -802.10961914063, -482.76303100586, -72.031784057617 },
        { -837.58489990234, -448.11038208008, -66.900520324707 },
    },
    spots = {
        { -805.10235595703, -522.18481445313, -76.509552001953 }, { -830.16162109375, -501.72399902344, -75.308853149414 },
        { -801.45025634766, -482.14279174805, -72.430290222168 }, { -774.16882324219, -543.85192871094, -70.843231201172 },
        { -836.62390136719, -447.73599243164, -67.523155212402 }, { -797.11517333984, -450.45199584961, -75.254554748535 },
        { -784.56195068359, -494.86532592773, -77.099189758301 }, { -785.21295166016, -525.48364257813, -76.74055480957 },
        { -778.27117919922, -517.89770507813, -76.839736938477 }, { -794.85504150391, -517.11480712891, -76.919937133789 },
        { -817.5712890625, -444.79592895508, -69.854766845703 }, { -846.90063476563, -462.55258178711, -73.36597442627 },
        { -831.78851318359, -454.93270874023, -75.843650817871 }, { -801.57800292969, -504.98147583008, -77.086730957031 },
        { -751.25091552734, -511.12908935547, -70.244316101074 }, { -791.36975097656, -504.45809936523, -77.104125976563 },
        { -770.92211914063, -494.55117797852, -77.249656677246 }, { -770.86840820313, -503.8102722168, -76.973587036133 },
        { -765.11456298828, -509.98376464844, -76.259269714355 }, { -817.66571044922, -513.65270996094, -76.913093566895 },
        { -836.44177246094, -516.2626953125, -73.941352844238 }, { -815.05676269531, -530.40093994141, -67.079536437988 },
        { -800.54931640625, -542.06457519531, -72.860763549805 }, { -815.6826171875, -473.13879394531, -75.65795135498 },
        { -843.13671875, -482.81658935547, -75.488655090332 }, { -756.47723388672, -496.32144165039, -72.570579528809 },
        { -851.44897460938, -495.53750610352, -71.708053588867 }, { -861.66217041016, -489.93798828125, -66.198654174805 },
        { -825.69116210938, -537.87036132813, -70.639915466309 }, { -839.84307861328, -531.89318847656, -66.153251647949 },
        { -858.91076660156, -527.14190673828, -54.823673248291 }, { -799.75384521484, -492.43728637695, -77.088050842285 },
        { -810.42504882813, -496.8430480957, -77.023551940918 }, { -818.67932128906, -503.12701416016, -76.798812866211 },
        { -825.21807861328, -485.21640014648, -75.660850524902 }, { -849.52838134766, -479.50891113281, -75.028053283691 },
        { -746.60015869141, -475.27471923828, -75.383903503418 }, { -773.15869140625, -453.16439819336, -74.725547790527 },
        { -754.40704345703, -458.60607910156, -72.900062561035 }, { -760.13922119141, -482.11743164063, -75.827163696289 },
    },
    models = { 854 },
}

-- ===== Настройки (imgui-значения по секциям: g - общие, f - ферма, m - шахта) =====
local C = { g = {}, f = {}, m = {}, def = { g = {}, f = {}, m = {} }, win = imgui.new.bool(false),
    tok = imgui.new.char[128](), chat = imgui.new.char[32](), pref = imgui.new.char[32]() }
local function reg(sec, list)
    local ds = DEFAULT_SETTINGS[sec] or {}
    for _, a in ipairs(list) do
        local d = ds[a[1]]
        if d == nil or type(d) ~= type(a[3]) then d = a[3] end       -- ключа нет в стоковом конфиге - остаётся прежнее значение
        C[sec][a[1]], C.def[sec][a[1]] = imgui.new[a[2]](d), d
    end
end
reg('g', {
    { 'run', 'bool', false }, { 'rot', 'float', 0.10 },
    { 'startWait', 'int', 150 }, { 'delayHit', 'int', 80 },
    { 'tg', 'bool', false }, { 'anti', 'bool', true }, { 'pause', 'bool', true }, { 'onlyMe', 'bool', false },
    { 'eat', 'bool', false }, { 'eatBelow', 'int', 30 }, { 'invHunger', 'bool', false },
    { 'stopChips', 'bool', true }, { 'eatEvery', 'int', 10 },
    { 'tea', 'bool', false }, { 'teaMin', 'int', 180 },
    { 'shSteer', 'bool', true }, { 'shRadius', 'float', 10.0 }, { 'shDelay', 'int', 300 },
    { 'shDead', 'float', 6.0 }, { 'shLook', 'float', 4.0 },
    { 'shNitro', 'bool', false }, { 'shNitroKey', 'int', 0 }, { 'shNitroSpd', 'float', 400.0 },
    { 'shCharge', 'bool', false },
})
reg('f', {
    { 'flax', 'bool', true }, { 'cotton', 'bool', true }, { 'pick', 'float', 1.6 },
    { 'clickInt', 'int', 70 }, { 'clickJit', 'int', 30 }, { 'gameTime', 'int', 10000 },
    { 'startChk', 'bool', true }, { 'startSec', 'float', 2.0 },
    { 'skin', 'bool', false }, { 'mnCd', 'int', 300 }, { 'mnX', 'int', 0 }, { 'mnY', 'int', 0 },
    { 'mnOpen', 'int', 700 }, { 'mnEsc', 'bool', false },
    { 'occR', 'float', 3.0 },
})
reg('m', {
    { 'pick', 'float', 1.4 }, { 'seeDelay', 'float', 0.5 }, { 'useAlt', 'bool', false },
    { 'clickInt', 'int', 450 }, { 'clickJit', 'int', 50 }, { 'gameTime', 'int', 12000 },
    { 'maxRepeat', 'int', 3 }, { 'wander', 'bool', true }, { 'wanderR', 'float', 10.0 },
    { 'waitMin', 'int', 2 }, { 'waitMax', 'int', 6 }, { 'avoid', 'bool', true }, { 'jump', 'bool', true },
    { 'occR', 'float', 2.5 }, { 'zoneR', 'float', 3.0 }, { 'startChk', 'bool', true }, { 'startSec', 'float', 5.0 },
})

-- ===== Состояние =====
-- act: какой бот включён ('f' / 'm' / nil), cur: какой бот исполняется в данный момент (для остановки при переключении)
local R = {
    act = nil, cur = nil, st = 'Выключено', off = '', dirty = false, lastSave = os.clock(),
    skin = { preset = 1, hex = 0x229ED9, hex2 = nil }, skinDirty = true, skinNote = 0,
    adminMsg = '', adminId = '', awaiting = false, tgErr = '',
    hunger = nil, hungerT = 0, lastEat = os.clock(), eatBlock = 0, noChips = false, eatReq = false,
    teaKey = 0, teaAt = 0, binding = false, teaReq = false, teaRetry = 0, saveNote = 0, fps = 0,
    cefT = 0, cefLearned = false, cefLearnedF = false, minionAt = -1e9, minionRetry = 0, minionReq = false, mnBinding = false, lootT = 0, lmb = false, pid = nil,
}
local STATS, SESS = { f = {}, m = {} }, { f = {}, m = {} }
for b, list in pairs(RES) do
    for _, r in ipairs(list) do STATS[b][r[1]], SESS[b][r[1]] = 0, 0 end
end
local F = { black = {}, cache = {}, cacheT = 0 }
local M = {
    black = {}, spots = {}, stairs = {}, wp = {}, models = { [854] = true }, zones = {}, chs = {},
    ores = {}, nOres = 0, trk = {}, anchor = { x = 0, y = 0, z = 0 }, fail = 0,
    jumpUntil = 0, jumpHeld = false, labelT = -10, labelRes = false, pedsT = 0, peds = {},
}
local TG = { pending = {}, seq = 0, errs = 0, backoff = 0, offset = nil, first = true, polling = false, pollAt = 0 }
local S = {
    run = false, target = 'B', phase = 'drive', phaseUntil = 0, grace = 0, stallT = nil,
    A = nil, B = nil, listening = false, chargeVk = 0x31, lastTick = 0,
    lastShard = '', shT = 0,
    held = {}, nitroVk = nil, straightSince = nil, cruiseLatch = false,
    ch = { active = false, stage = 'tap', count = 0, nextAt = 0, pressedVk = nil, releaseAt = 0, deadline = 0 },
    rp = { active = false, stage = '', nextAt = 0, count = 0, pressedVk = nil, releaseAt = 0, deadline = 0 },
    repairing = false, repairReq = false, repairBlock = 0, lastTrig = -100, engineBroken = 0,
    shards = {}, off = '', eating = false,
    turnStallT = nil,
}

-- ===== Утилиты =====
local function msg(t) sampAddChatMessage('[RB] ' .. t, 0x66CCFF) end
local function esc(s) return (tostring(s):gsub('%%', '%%%%')) end
local function normAngle(a)
    while a >  math.pi do a = a - 2 * math.pi end
    while a < -math.pi do a = a + 2 * math.pi end
    return a
end
local function dist2d(x1, y1, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) end
local function setBuf(buf, str, size)
    ffi.fill(buf, size, 0)
    ffi.copy(buf, (tostring(str or '')):sub(1, size - 1))
end
local function writeJson(path, t)
    if not doesDirectoryExist(DIR) then createDirectory(DIR) end
    if not doesDirectoryExist(CFGDIR) then createDirectory(CFGDIR) end
    for _, d in ipairs({ '\\settings', '\\themes' }) do
        if not doesDirectoryExist(CFGDIR .. d) then createDirectory(CFGDIR .. d) end
    end
    local f = io.open(path, 'w')
    if not f then return false end
    f:write(encodeJson(t)); f:close()
    return true
end
local function readJson(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local s = f:read('*a'); f:close()
    local ok, t = pcall(decodeJson, s)
    if ok and type(t) == 'table' then return t end
end

-- ===== Единый конфиг: config\rodinabot.json =====
local function buildCfg(withStats)
    local o = {
        tg = { tok = ffi.string(C.tok), chat = ffi.string(C.chat), pref = ffi.string(C.pref) },
        tea = { key = R.teaKey, at = R.teaAt }, cef = R.cefLearned, cefF = R.cefLearnedF,
        stats = withStats and STATS or nil,
        ui = withStats and { preset = R.skin.preset, color = R.skin.hex, color2 = R.skin.hex2 } or nil,
        g = {}, f = {}, m = {}, sh = { a = S.A, b = S.B, vk = S.chargeVk, shards = S.shards },
    }
    for sec in pairs({ g = 1, f = 1, m = 1 }) do
        for k, v in pairs(C[sec]) do o[sec][k] = v[0] end
    end
    o.m.spots, o.m.stairs, o.m.wp, o.m.models = M.spots, M.stairs, M.wp, {}
    o.m.zones, o.m.chs = M.zones, M.chs
    for k in pairs(M.models) do o.m.models[#o.m.models + 1] = k end
    return o
end

local function saveCfg()
    writeJson(CFG, buildCfg(true))
    R.dirty = false
    R.lastSave = os.clock()
end

-- применяет таблицу настроек (основной или именной конфиг); отсутствующие ключи остаются как есть
local function applyCfg(c, main)             -- main: основной файл (там же цвета интерфейса); именные конфиги цвета не трогают
    for sec in pairs({ g = 1, f = 1, m = 1 }) do
        local s = c[sec]
        if type(s) == 'table' then
            for k, v in pairs(C[sec]) do
                if s[k] ~= nil and type(s[k]) == type(v[0]) then v[0] = s[k] end
            end
        end
    end
    local t = c.tg or {}
    setBuf(C.tok, t.tok, 128); setBuf(C.chat, t.chat, 32); setBuf(C.pref, t.pref, 32)
    if type(c.tea) == 'table' then R.teaKey, R.teaAt = tonumber(c.tea.key) or 0, tonumber(c.tea.at) or 0 end
    R.cefLearned = c.cef and true or false
    R.cefLearnedF = c.cefF and true or false
    if type(c.stats) == 'table' then
        for b in pairs(STATS) do
            for k in pairs(STATS[b]) do STATS[b][k] = tonumber(type(c.stats[b]) == 'table' and c.stats[b][k]) or 0 end
        end
    end
    if main and type(c.ui) == 'table' then
        local p, h = tonumber(c.ui.preset), tonumber(c.ui.color)
        if p and h and p >= 0 and p <= 6 and h >= 0 and h <= 0xFFFFFF then
            R.skin.preset, R.skin.hex, R.skinDirty = math.floor(p), math.floor(h), true
        end
        local h2 = tonumber(c.ui.color2)
        R.skin.hex2 = (h2 and h2 >= 0 and h2 <= 0xFFFFFF) and math.floor(h2) or nil
        R.skinDirty = true
    end
    if type(c.sh) == 'table' then
        if type(c.sh.a) == 'table' then S.A = c.sh.a end
        if type(c.sh.b) == 'table' then S.B = c.sh.b end
        S.chargeVk = tonumber(c.sh.vk) or S.chargeVk
        if type(c.sh.shards) == 'table' then S.shards = c.sh.shards end
    end
    if type(c.m) == 'table' then
        for _, k in ipairs({ 'spots', 'stairs', 'wp' }) do
            if type(c.m[k]) == 'table' then M[k] = c.m[k] end
        end
        for _, k in ipairs({ 'zones', 'chs' }) do
            if type(c.m[k]) == 'table' then
                M[k] = {}
                for _, v in ipairs(c.m[k]) do
                    if type(v) == 'table' and tonumber(v[1]) and tonumber(v[2]) and tonumber(v[3]) then
                        M[k][#M[k] + 1] = { tonumber(v[1]), tonumber(v[2]), tonumber(v[3]) }
                    end
                end
            end
        end
        if type(c.m.models) == 'table' then
            M.models = { [854] = true }
            for _, m in ipairs(c.m.models) do M.models[tonumber(m)] = true end
        end
    end
end

local function loadCfg()
    local c = readJson(CFG)
    if not c then                                   -- миграция со старых отдельных конфигов
        if not (readJson(DIR .. '\\rodinafarm_cfg.json') or readJson(DIR .. '\\minebot_cfg.json') or readJson(DIR .. '\\minebot_spots.json')) then
            local function cp(t) local o = {} for i, v in ipairs(t) do o[i] = type(v) == 'table' and cp(v) or v end return o end
            M.spots, M.stairs, M.zones, M.chs = cp(DEFAULT_MAP.spots), cp(DEFAULT_MAP.stairs), cp(DEFAULT_MAP.zones), cp(DEFAULT_MAP.chs)
            for _, m in ipairs(DEFAULT_MAP.models) do M.models[m] = true end
            return
        end
        local o = readJson(DIR .. '\\rodinafarm_cfg.json') or readJson(DIR .. '\\minebot_cfg.json')
        if o then setBuf(C.tok, o.token, 128); setBuf(C.chat, o.chat, 32); setBuf(C.pref, o.prefix, 32) end
        local sp = readJson(DIR .. '\\minebot_spots.json')
        if sp then
            M.spots, M.stairs, M.wp = sp.spots or {}, sp.stairs or {}, sp.waypoints or {}
            for _, m in ipairs(sp.models or {}) do M.models[tonumber(m)] = true end
        end
        return
    end
    applyCfg(c, true)
end

-- ===== Именные конфиги: настройки бота - config\RodinaBot\settings, цвета интерфейса - config\RodinaBot\themes =====
-- у каждой папки свой менеджер (CM.cfg / CM.th) и свой last_cfg.json; настройки и цвета друг в друга не попадают
local CM = { M = {} }
CM.M.__index = CM.M
function CM.new(kind, dir, build, apply)
    return setmetatable({ kind = kind, dir = dir, build = build, apply = apply, list = {}, selName = nil, cur = nil, scanT = -10,
        del = nil, delT = 0, msg = '', msgOk = true, msgT = 0, rstT = 0, buf = imgui.new.char[128](),
        last = dir .. '\\last_cfg.json' }, CM.M)
end

function CM.M:path(name) return self.dir .. '\\' .. name .. '.json' end

function CM.M:say(text, ok) self.msg, self.msgOk, self.msgT = text, ok, os.clock() + 4 end

-- имя в cp1251: без запрещённых символов Windows, не пустое, не служебное
function CM.clean(name)
    name = name:gsub('[%c\\/:*?"<>|]', ''):gsub('^%s+', ''):gsub('%s+$', ''):gsub('%.+$', '')
    name = name:sub(1, 40)
    if name:lower() == 'last_cfg' then return '' end
    return name
end

function CM.M:scan()
    self.scanT = os.clock(); self.scanned = true
    local list = {}
    pcall(function()
        local h, f = findFirstFile(self.dir .. '\\*.json')
        while h and f do
            if f:lower() ~= 'last_cfg.json' then list[#list + 1] = f:sub(1, -6) end
            f = findNextFile(h)
        end
        if h then findClose(h) end
    end)
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    self.list = list
    -- выбор хранится по ИМЕНИ (а не по индексу): список пересканируется и пересортировывается, индекс «уплывал»
    local function find(name)
        if not name then return nil end
        for _, n in ipairs(list) do if n:lower() == name:lower() then return n end end
    end
    self.selName = find(self.selName) or find(self.cur) or list[1]
end

function CM.M:setCur(name)
    self.cur = name
    setBuf(self.buf, name and u8(name) or '', 128)
    writeJson(self.last, { name = name and u8(name) or '' })
end

function CM.M:save(name)
    if not writeJson(self:path(name), self.build()) then return false end
    self:setCur(name); self.selName = name; self:scan()
    return true
end

function CM.M:load(name)
    local c = readJson(self:path(name))
    if not c or self.apply(c) == false then return false end
    self:setCur(name); self.selName = name; saveCfg()
    return true
end

function CM.M:delete(name)
    if not os.remove(self:path(name)) then return false end
    if self.cur == name then self:setCur(nil) end
    self:scan()
    return true
end

-- при старте: подхватить последний использованный конфиг (если его нет - остаются настройки по умолчанию / основной файл)
function CM.M:autoLoad()
    local l = readJson(self.last)
    if type(l) ~= 'table' or type(l.name) ~= 'string' or l.name == '' then return false end
    local okD, dec = pcall(u8.decode, u8, l.name)
    local name = okD and CM.clean(dec) or ''
    if name ~= '' and self:load(name) then return true end
    return false
end

-- конфиги настроек: только параметры бота (buildCfg(false) не содержит ни цветов, ни статистики; applyCfg(c) цвета не читает)
CM.cfg = CM.new('cfg', CFGDIR .. '\\settings', function() return buildCfg(false) end, function(c) applyCfg(c) end)

local function addRes(b, k, n)
    STATS[b][k] = STATS[b][k] + n
    SESS[b][k] = SESS[b][k] + n
    R.dirty = true
end

-- ===== Ввод (клавиши и клики только когда окно игры в фокусе) =====
local pidBuf = ffi.new('unsigned long[1]')

local function alive() return R.act ~= nil and R.act == R.cur end

local function gameActive()
    if sampIsChatInputActive() or sampIsDialogActive() then return false end
    if type(isGameWindowForeground) == 'function' then
        local ok, r = pcall(isGameWindowForeground)
        if ok and r then return true end
    end
    local ok, res = pcall(function()
        R.pid = R.pid or ffi.C.GetCurrentProcessId()
        local fg = user32.GetForegroundWindow()
        if fg == nil then return false end
        user32.GetWindowThreadProcessId(fg, pidBuf)
        return pidBuf[0] == R.pid
    end)
    if ok then return res and true or false end
    return true
end

local function moveFwd(on)
    if on then
        setGameKeyState(1, -255)
        if C.g.run[0] then setGameKeyState(16, 255) end
    else
        setGameKeyState(1, 0)
        setGameKeyState(16, 0)
    end
end

local function waitFocus()
    if gameActive() then return 0 end
    local t = os.clock()
    moveFwd(false)
    while alive() and not gameActive() do
        R.st = 'Пауза: окно игры не в фокусе'
        wait(100)
    end
    return os.clock() - t
end

local function tapKey(vk, hold)
    if not gameActive() then return false end
    local sc = user32.MapVirtualKeyA(vk, 0)
    local h = user32.GetForegroundWindow()
    local sys = (vk == 0x12)
    user32.keybd_event(vk, sc, 0, 0)
    if h ~= nil then
        user32.PostMessageA(h, sys and 0x0104 or 0x0100, vk, 1 + sc * 65536 + (sys and 0x20000000 or 0))
    end
    wait(hold or 60)
    user32.keybd_event(vk, sc, 2, 0)
    if h ~= nil then
        user32.PostMessageA(h, sys and 0x0105 or 0x0101, vk, 1 + sc * 65536 + 0xC0000000 + (sys and 0x20000000 or 0))
    end
    return true
end

local function clickLMB()
    if not gameActive() then return false end
    if C.win[0] then
        R.st = 'Закройте меню /rfbot - клики заблокированы'
        return false
    end
    user32.mouse_event(0x0002, 0, 0, 0, 0)
    R.lmb = true
    wait(25)
    user32.mouse_event(0x0004, 0, 0, 0, 0)
    R.lmb = false
    return true
end

local lastRot = os.clock()
local turn = { t0 = 0, ramp = 0.15, rate = 1.0, curve = 2.0, last = 0 }
local function smoothLookAt(tx, ty)
    local now = os.clock()
    local gap = now - lastRot
    local dt = math.min(gap, 0.1)
    lastRot = now
    local px, py = getCharCoordinates(PLAYER_PED)
    local cx, cy = getActiveCameraCoordinates()
    local diff = normAngle(math.atan2(ty - py, tx - px) - math.atan2(py - cy, px - cx))
    local ad = math.abs(diff)
    -- ease only big turns (new node); fine aim (<0.5 rad) stays exactly as before
    local k = 1
    if ad > 0.5 then
        if gap > 0.25 or ad > turn.last + 0.3 then
            turn.t0 = now
            turn.ramp = 0.12 + math.random() * 0.14
            turn.rate = 0.8 + math.random() * 0.5
            turn.curve = 1.4 + math.random()
        end
        local r = math.min(1, (now - turn.t0) / turn.ramp)
        k = (0.3 + 0.7 * r ^ turn.curve) * turn.rate * (1 + (math.random() - 0.5) * 0.14)
    end
    turn.last = ad
    local keep = math.max(0, 1 - C.g.rot[0])
    local step = diff * (1 - keep ^ (dt * 60)) * k
    local minStep = 2.0 * dt * math.min(k, 1)
    if math.abs(step) < minStep then step = minStep * (diff >= 0 and 1 or -1) end
    if math.abs(step) > ad then step = diff end
    memory.setfloat(CAM_H, normAngle(memory.getfloat(CAM_H) + step))
    return ad
end

-- ===== Обход препятствий / прыжки (только для шахты) =====
local function ray(x1, y1, z1, x2, y2, z2)
    local ok, cp = processLineOfSight(x1, y1, z1, x2, y2, z2, true, false, false, true, false, false, false, false)
    if not ok then return false end
    local nz
    if type(cp) == 'table' and type(cp.normal) == 'table' then nz = cp.normal[3] or cp.normal.z end
    return true, nz
end

-- nil / 'wall' (обходить) / 'step' (низкий выступ - прыжок)
local function blockKind(px, py, pz, ang, len)
    local cs, sn = math.cos(ang), math.sin(ang)
    local zl, lowHit = pz - 0.55, false
    for o = -1, 1 do
        local ox, oy = px - sn * 0.35 * o, py + cs * 0.35 * o
        local hit, nz = ray(ox, oy, zl, ox + cs * len, oy + sn * len, zl)
        if hit and (nz == nil or math.abs(nz) < 0.7) then lowHit = true break end
    end
    if not lowHit then return nil end
    local hit2, nz2 = ray(px, py, pz + 0.6, px + cs * len, py + sn * len, pz + 0.6)
    if hit2 and (nz2 == nil or math.abs(nz2) < 0.7) then return 'wall' end
    return 'step'
end

local AV_OFFS = { 0.5, 0.9, 1.4, 2.0 }
local function chooseAvoid(px, py, pz, aim, prefSide)
    local first = prefSide ~= 0 and prefSide or (math.random() < 0.5 and 1 or -1)
    for i = 1, #AV_OFFS do
        for _, s in ipairs({ first, -first }) do
            if blockKind(px, py, pz, aim + AV_OFFS[i] * s, 3.2) ~= 'wall' then return AV_OFFS[i] * s, s end
        end
    end
end

local function jumpPress(now) M.jumpUntil = now + 0.15 end
local function jumpTick(now)
    if now < M.jumpUntil then setGameKeyState(14, 255); M.jumpHeld = true
    elseif M.jumpHeld then setGameKeyState(14, 0); M.jumpHeld = false end
end

-- Human-like strafe (A/D). If strafes go to the wrong side, set STRAFE_SIGN = -1
local STRAFE_SIGN = 1
local function strafeSet(v) setGameKeyState(0, v * STRAFE_SIGN) end


-- ===== Зоны-препятствия (/rbzone) и ЧС спавна жил (/rbchs) =====
local ZONE_BUF = 0.8
local function nearChs(x, y, z)
    for i = 1, #M.chs do
        local c = M.chs[i]
        local dx, dy, dz = c[1] - x, c[2] - y, c[3] - z
        if dx * dx + dy * dy + dz * dz < 4.0 then return true end
    end
    return false
end

-- плавное смещение курса вокруг круглых зон (радиус + буфер); st.side хранит сторону обхода
local function zoneSteer(px, py, aim, tx, ty, st)
    local rr = C.m.zoneR[0] + ZONE_BUF
    local best, bestAbs = 0, 0
    local dT = dist2d(px, py, tx, ty)
    for i = 1, #M.zones do
        local zn = M.zones[i]
        local cx, cy = zn[1], zn[2]
        local applied = false
        if (tx - cx) ^ 2 + (ty - cy) ^ 2 >= rr * rr then
            local dx, dy = cx - px, cy - py
            local dc = math.sqrt(dx * dx + dy * dy)
            if dc > 0.01 and dc < rr + 8 then
                local rel = normAngle(math.atan2(dy, dx) - aim)
                if dc * math.cos(rel) - rr <= dT then
                    local t = dc <= rr and 1.5708 or math.min(1.5708, math.asin(rr / dc) * 1.05)
                    if math.abs(rel) < t then
                        local s = st.side[i] or (rel >= 0 and 1 or -1)
                        st.side[i] = s
                        applied = true
                        local w = dc <= rr and 1 or math.min(1, (rr + 8 - dc) / 6)
                        local o = math.max(-1.4, math.min(1.4, (rel - s * t) * w))
                        if math.abs(o) > bestAbs then best, bestAbs = o, math.abs(o) end
                    end
                end
            end
        end
        if not applied then st.side[i] = nil end
    end
    return best
end

-- Единый walkTo. slack (ферма): упёрлись рядом с целью - считаем, что дошли. hopZ (шахта): высота цели.
local function walkTo(x, y, stop, timeout, stopFn, hopZ, slack)
    local mine = R.cur == 'm'
    local t0 = os.clock()
    local av = { off = 0, untilT = 0, side = 0 }
    local nextProbe, nextFn, nextHop, nextStep = 0, 0, 0, 0
    local nextStuck = os.clock() + 0.7
    local sx, sy = getCharCoordinates(PLAYER_PED)
    local stuck, diff = 0, 0
    local weaveAmp, weaveF, weavePh = 0.04 + math.random() * 0.05, 0.7 + math.random() * 0.8, math.random() * 6.28
    local stf = { dir = 0, untilT = 0, nextT = os.clock() + 0.5 + math.random(), bal = 0 }
    local zs, zPrev, zst = 0, os.clock(), { side = {} }
    local function finish(res)
        moveFwd(false)
        strafeSet(0)
        M.jumpUntil = 0
        jumpTick(os.clock())
        return res
    end
    while alive() do
        wait(0)
        local p = waitFocus()
        if p > 0 then
            t0 = t0 + p; nextStuck = os.clock() + 0.7
            strafeSet(0); stf.dir = 0; stf.nextT = os.clock() + 1
        end
        local now = os.clock()
        local px, py, pz = getCharCoordinates(PLAYER_PED)
        local d = dist2d(px, py, x, y)
        if d <= stop then return finish(true) end
        if stopFn and now >= nextFn then
            nextFn = now + 0.25
            if stopFn() then return finish(false) end
        end
        if now - t0 > timeout then return finish(false) end

        local aim = math.atan2(y - py, x - px)
        if mine and C.m.avoid[0] and d > 3.0 and now >= nextProbe then
            nextProbe = now + 0.1
            if av.off ~= 0 and now >= av.untilT then av.off = 0 end
            if av.off == 0 and blockKind(px, py, pz, aim, 2.6) == 'wall' then
                local off, side = chooseAvoid(px, py, pz, aim, av.side)
                if off then av.off, av.side, av.untilT = off, side, now + 1.4 end
            end
        end
        -- slow aim weave (+-2..5 deg), fades to 0 within ~3 m of the target
        local far = d - stop
        local wv = 0
        if far > 3.0 and av.off == 0 and stuck == 0 then
            wv = weaveAmp * math.sin(now * weaveF + weavePh) * math.min(1, (far - 3.0) / 5.0)
        end
        local zt = 0
        if mine and #M.zones > 0 then zt = zoneSteer(px, py, aim, x, y, zst) end
        local zdt = math.min(now - zPrev, 0.1); zPrev = now
        zs = zs + (zt - zs) * math.min(1, zdt * 6)
        if math.abs(zs) < 0.002 then zs = 0 end
        local a = aim + av.off + wv + zs
        diff = smoothLookAt(px + math.cos(a) * 4, py + math.sin(a) * 4)
        moveFwd(diff < 0.8)

        -- micro-strafe: only far from target, aligned, no avoidance/stuck/climb/jump
        local calm = far > 4.0 and diff < 0.3 and av.off == 0 and stuck == 0
            and not (hopZ and hopZ - pz > 0.6) and now >= (M.jumpUntil or 0)
        if stf.dir ~= 0 then
            if calm and now < stf.untilT then
                strafeSet(stf.dir * 255)
            else
                stf.dir = 0; strafeSet(0)
                stf.nextT = now + 0.7 + math.random() * 1.6
            end
        elseif calm and now >= stf.nextT then
            local s = stf.bal > 0 and -1 or (stf.bal < 0 and 1 or (math.random() < 0.5 and -1 or 1))
            if math.random() < 0.25 then s = -s end
            local ca, sa = math.cos(a), math.sin(a)
            if ray(px, py, pz - 0.55, px + sa * s * 1.1, py - ca * s * 1.1, pz - 0.55) then
                stf.nextT = now + 0.3
            else
                stf.dir, stf.untilT = s, now + 0.08 + math.random() * 0.14
                stf.bal = math.max(-2, math.min(2, stf.bal + s))
                strafeSet(s * 255)
            end
        end

        if mine and C.m.jump[0] and now >= nextHop and diff < 0.5 then
            local doHop = false
            if hopZ and hopZ - pz > 0.9 and d < 3.5 then doHop = true
            elseif now >= nextStep then
                nextStep = now + 0.12
                if blockKind(px, py, pz, aim + av.off, 1.3) == 'step' then doHop = true end
            end
            if doHop then jumpPress(now); nextHop = now + 0.9 end
        end
        jumpTick(now)

        if now >= nextStuck then
            nextStuck = now + 0.7
            local moved = dist2d(px, py, sx, sy)
            sx, sy = px, py
            if moved < 0.35 and diff < 0.8 then
                stuck = stuck + 1
                if d <= stop + (slack or 1.3) then return finish(true) end
                if mine then
                    if stuck == 2 and C.m.jump[0] then jumpPress(now)
                    elseif stuck >= 3 then
                        av.side = (av.side == 0) and 1 or -av.side
                        av.off, av.untilT = 1.6 * av.side, now + 1.2
                    end
                    if stuck >= 7 then return finish(false) end
                end
            else
                stuck = 0
            end
        end
    end
    return finish(false)
end

-- ===== Telegram: воркеры (отправка и long-poll отдельными потоками) =====
local function urlencode(s)
    return (tostring(s):gsub('[^%w%-%._~]', function(c) return ('%%%02X'):format(c:byte()) end))
end

local function tgWorkerBody(inCh, outCh)
    local effil = require 'effil'
    local requests = require 'requests'
    while true do
        effil.yield()
        local job = inCh:pop(0.3)
        if job then
            local ok, res = pcall(requests.request, 'GET', job.url, {})
            if ok and type(res) == 'table' then
                outCh:push({ id = job.id, ok = true, body = tostring(res.text) })
            else
                outCh:push({ id = job.id, ok = false, body = tostring(res) })
            end
        end
    end
end

local function tgFail(err)
    R.tgErr = tostring(err)
    TG.errs = TG.errs + 1
    TG.backoff = os.clock() + math.min(60, 5 * TG.errs)
end

local function tgPump()
    if not TG.out then return end
    local r = TG.out:pop(0) or TG.outp:pop(0)
    while r do
        local p = TG.pending[r.id]; TG.pending[r.id] = nil
        local cb = p and p.cb
        if r.ok then
            local ok, t = pcall(decodeJson, r.body)
            if ok and type(t) == 'table' then
                if t.ok == false then R.tgErr = tostring(t.description or 'error')
                else R.tgErr = ''; TG.errs = 0 end
                if cb then cb(t) end
            else
                tgFail('Некорректный ответ Telegram')
                if cb then cb(nil) end
            end
        else
            tgFail(r.body)
            if cb then cb(nil) end
        end
        r = TG.out:pop(0) or TG.outp:pop(0)
    end
    local now = os.clock()
    for id, p in pairs(TG.pending) do
        if now - p.t > 60 then
            TG.pending[id] = nil
            if p.cb then p.cb(nil) end
        end
    end
end

local function tgCall(method, params, cb)
    if not HAVE_TG then R.tgErr = okR and 'Нет библиотеки effil' or 'Нет библиотеки requests' return end
    local token = ffi.string(C.tok)
    if token == '' then return end
    if not TG.w then
        TG.in_, TG.out = effil.channel(), effil.channel()
        TG.w = effil.thread(tgWorkerBody)(TG.in_, TG.out)
        TG.inp, TG.outp = effil.channel(), effil.channel()
        TG.wp = effil.thread(tgWorkerBody)(TG.inp, TG.outp)
    end
    local q = {}
    for k, v in pairs(params or {}) do q[#q + 1] = urlencode(k) .. '=' .. urlencode(v) end
    local url = 'https://api.telegram.org/bot' .. token .. '/' .. method .. '?' .. table.concat(q, '&')
    TG.seq = TG.seq + 1
    TG.pending[TG.seq] = { cb = cb, t = os.clock() }
    local ch = (method == 'getUpdates') and TG.inp or TG.in_
    ch:push({ id = TG.seq, url = url })
end

local function tgSend(text, markup, chatOverride)
    if not C.g.tg[0] and not chatOverride then return end
    local chat = chatOverride or ffi.string(C.chat)
    if chat == '' then return end
    local p = { chat_id = chat, text = text:sub(1, 3800) }
    if markup then p.reply_markup = encodeJson(markup) end
    tgCall('sendMessage', p)
end

local function tgEdit(chat, mid, text, markup)
    tgCall('editMessageText', { chat_id = chat, message_id = tostring(mid), text = text:sub(1, 3800), reply_markup = encodeJson(markup) })
end

-- ===== Чай =====
local function keyName(id)
    return (okV and vkeys.id_to_name(id)) or ('код ' .. tostring(id))
end

local function teaDue()
    if not C.g.tea[0] or R.teaKey == 0 then return false end
    if R.teaAt == 0 then R.teaAt = os.time(); R.dirty = true; return false end
    if os.clock() < R.teaRetry then return false end
    return os.time() - R.teaAt >= C.g.teaMin[0] * 60
end

local function useTea(src)
    if R.teaKey == 0 then return end
    if not tapKey(R.teaKey, 90) then
        R.teaRetry = os.clock() + 10
        msg('Чай не использован: окно игры не в фокусе')
        return
    end
    R.teaAt = os.time(); R.dirty = true
    msg('Использован чай (' .. keyName(R.teaKey) .. ')')
    if src == 'timer' then tgSend(E.tea .. ' ' .. u8'Чай использован по таймеру') end
    wait(800)
end

local function requestTea()
    if R.act then R.teaReq = true
    else lua_thread.create(function() useTea('manual') end) end
end

local function captureKey()
    R.binding = true
    wait(400)
    local t0 = os.clock()
    while R.binding and os.clock() - t0 < 10 do
        wait(0)
        for k = 3, 254 do
            if k ~= 0x1B and isKeyDown(k) then
                R.teaKey = k; R.binding = false; saveCfg()
                return
            end
        end
    end
    R.binding = false
end

-- ===== Авто-еда =====
local function needEat()
    if not C.g.eat[0] then return false end
    local now = os.clock()
    if now < R.eatBlock or now - R.lastEat < 25 then return false end
    if R.hunger and now - R.hungerT < 600 then
        local v = C.g.invHunger[0] and (100 - R.hunger) or R.hunger
        return v < C.g.eatBelow[0]
    end
    return now - R.lastEat > C.g.eatEvery[0] * 60
end

local function eatNow()
    moveFwd(false)
    R.st = 'Ем чипсы'
    R.noChips = false
    sampSendChat('/eat')
    R.lastEat = os.clock()
    wait(2500)
    if R.noChips then
        R.noChips = false
        if C.g.stopChips[0] then
            R.off = 'Закончились чипсы'
            R.act = nil
            msg('Закончились чипсы - бот выключен')
            tgSend(E.warn .. ' ' .. u8'Закончились чипсы. Бот выключен.')
        else
            R.eatBlock = os.clock() + 300
            msg('Закончились чипсы - продолжаю без еды')
            tgSend(E.warn .. ' ' .. u8'Закончились чипсы. Работа продолжается без еды.')
        end
        return false
    end
    return true
end

-- ===== Фарм осколков (A<->B на машине) =====
local SH_TOTAL, SH_INTERVAL, SH_DEDUP = 100, 2.0, 3.0
local SH_STALL = 'Двигатель заглох'
local SH_DMG   = 'Ваш двигатель сильно поврежден. Для его починки вызовите механика с помощью телефона или используйте набор для починки!'
local VK = { W = 0x57, A = 0x41, D = 0x44, BACK = 0x08, DELETE = 0x2E, ALT = 0x12, LMB = 0x01, ENTER = 0x0D, N = 0x4E }
local SH_DRIVE = { VK.W, VK.A, VK.D, VK.BACK, VK.ALT, VK.LMB }
local SH_MOUSE = { [1] = 'ЛКМ', [2] = 'ПКМ', [4] = 'СКМ', [5] = 'Mouse4', [6] = 'Mouse5' }
local function shRand(a, b) return a + math.random() * (b - a) end
function S.keyName(vk) return SH_MOUSE[vk] or keyName(vk) end

function S.setKey(vk, on)
    on = on and true or false
    if (S.held[vk] or false) == on then return end
    S.held[vk] = on
    setVirtualKeyDown(vk, on)
end

function S.releaseDrive(force)
    S.nitroVk, S.straightSince, S.cruiseLatch = nil, nil, false
    for _, k in ipairs(SH_DRIVE) do
        if k ~= S.ch.pressedVk and k ~= S.rp.pressedVk and (force or S.held[k]) then
            S.held[k] = false; setVirtualKeyDown(k, false)
        end
    end
end

function S.releaseAll()
    S.releaseDrive(true)
    for _, k in ipairs({ S.chargeVk, VK.N, VK.ENTER }) do
        if k ~= 0 then S.held[k] = false; setVirtualKeyDown(k, false) end
    end
    S.ch.pressedVk, S.rp.pressedVk = nil, nil
end

function S.setNitro(on)
    local want = nil
    if on then want = (C.g.shNitroKey[0] == 0) and VK.ALT or VK.LMB end
    if S.nitroVk and S.nitroVk ~= want then S.setKey(S.nitroVk, false); S.nitroVk = nil end
    if want and S.nitroVk ~= want then S.setKey(want, true); S.nitroVk = want end
end

-- однократное нажатие клавиши (аппаратное, как tapKey); Delete - расширенная клавиша
function S.hwTap(vk)
    if not gameActive() then return false end
    lua_thread.create(function()
        local sc = user32.MapVirtualKeyA(vk, 0)
        local ext = (vk == VK.DELETE) and 1 or 0
        local lp = ext == 1 and 0x01000000 or 0
        local h = user32.GetForegroundWindow()
        user32.keybd_event(vk, sc, ext, 0)
        if h ~= nil then user32.PostMessageA(h, 0x0100, vk, 1 + sc * 65536 + lp) end
        wait(60)
        user32.keybd_event(vk, sc, ext + 2, 0)
        if h ~= nil then user32.PostMessageA(h, 0x0101, vk, 1 + sc * 65536 + 0xC0000000 + lp) end
    end)
    return true
end

-- бот прямо сейчас в точке разворота (A/B) и ещё не развернулся
function S.atPoint()
    if S.phase == 'pause' then return true end
    if S.phase ~= 'drive' then return false end
    local p = (S.target == 'A') and S.A or S.B
    if not p then return false end
    local x, y = getCharCoordinates(PLAYER_PED)
    return getDistanceBetweenCoords2d(x, y, p[1], p[2]) <= C.g.shRadius[0]
end

-- конфликт у точки: вместо Delete жмём Backspace (разворот), цель меняется на противоположную
function S.arrivalTurn()
    if not S.atPoint() then return false end
    if not S.hwTap(VK.BACK) then return false end
    S.target = (S.target == 'A') and 'B' or 'A'
    S.phase = 'drive'
    return true
end

function S.startCharge()
    if S.ch.active then return end
    if not S.run then msg('Фарм: автозарядка работает только при запущенном боте'); return end
    local now = os.clock()
    local turned = S.arrivalTurn()
    S.releaseDrive(true)
    local c = S.ch
    c.active, c.stage, c.count, c.nextAt, c.pressedVk, c.braked = true, 'brake', 0, turned and (now + 1.5) or 0, nil, turned
    c.deadline = now + 15.0
    S.stallT = nil
    msg(turned and 'Фарм: разворот (Backspace), затем зарядка' or 'Фарм: остановка (Delete), затем зарядка')
end

function S.stopCharge(reason)
    local was = S.ch.active
    S.ch.active, S.ch.stage, S.ch.count, S.ch.nextAt = false, 'tap', 0, 0
    S.releaseAll()
    S.stallT = nil
    S.grace = os.clock() + 4
    if was then msg(reason or 'Фарм: зарядка остановлена') end
end

function S.chargeTick(now)
    local c = S.ch
    if c.pressedVk and now >= c.releaseAt then S.setKey(c.pressedVk, false); c.pressedVk = nil end
    if not c.active or c.pressedVk or now < c.nextAt then return end
    if c.stage == 'brake' then
        S.releaseDrive(false)
        local car = isCharInAnyCar(PLAYER_PED) and storeCarCharIsInNoSave(PLAYER_PED) or nil
        if not car or getCarSpeed(car) < 0.1 then
            c.stage, c.nextAt = 'tap', now + shRand(0.3, 0.5)
        elseif now > c.deadline then
            S.stopCharge('Фарм: не удалось остановиться, зарядка отменена')
        elseif not c.braked then
            if S.hwTap(VK.DELETE) then c.braked = true end
            c.nextAt = now + 0.35
        else
            c.nextAt = now + 0.1
        end
    elseif c.stage == 'tap' then
        c.count = c.count + 1
        S.setKey(S.chargeVk, true)
        c.pressedVk, c.releaseAt = S.chargeVk, now + 0.06
        if c.count >= SH_TOTAL then c.stage, c.nextAt = 'final', now + 0.56
        else c.nextAt = now + SH_INTERVAL end
    elseif c.stage == 'final' then
        S.setKey(VK.N, true)
        c.pressedVk, c.releaseAt = VK.N, now + 0.06
        c.stage, c.nextAt = 'done', now + 0.08
    else
        c.active, c.count = false, 0
        S.grace = now + 4
        msg('Фарм: зарядка завершена')
    end
end

function S.rtap(vk, now, dur)
    S.setKey(vk, true)
    S.rp.pressedVk, S.rp.releaseAt = vk, now + dur
    return S.rp.releaseAt
end

function S.finishRepair(now, text)
    local r = S.rp
    r.active, r.stage = false, ''
    if r.pressedVk then S.setKey(r.pressedVk, false); r.pressedVk = nil end
    S.repairing = false
    S.engineBroken, S.repairBlock, S.grace = now + 3, now + 5, now + 6
    S.stallT, S.phase = nil, 'drive'
    msg(text)
end

function S.startRepair(now)
    if S.rp.active then return end
    if not S.run then return end
    if S.ch.active then S.stopCharge('Фарм: зарядка прервана, поломка двигателя') end
    if not isCharInAnyCar(PLAYER_PED) then return end
    local turned = S.arrivalTurn()
    S.releaseDrive(true)
    S.repairing = true
    local r = S.rp
    r.active, r.stage, r.count, r.nextAt, r.deadline, r.braked = true, 'brake', 0, turned and (now + 1.5) or now, now + 15.0, turned
    S.stallT = nil
    msg('Фарм: поломка двигателя, авторемонт')
end

function S.repairTick(now)
    local r = S.rp
    if r.pressedVk and now >= r.releaseAt then S.setKey(r.pressedVk, false); r.pressedVk = nil end
    if not r.active or r.pressedVk or now < r.nextAt then return end
    local st = r.stage
    if st == 'brake' then
        S.releaseDrive(false)
        local car = isCharInAnyCar(PLAYER_PED) and storeCarCharIsInNoSave(PLAYER_PED) or nil
        if not car then r.stage, r.count, r.nextAt = 'w', 0, now + shRand(0.5, 0.8)
        elseif getCarSpeed(car) < 0.1 then r.stage, r.nextAt = 'exit', now + shRand(0.2, 0.4)
        elseif now > r.deadline then S.finishRepair(now, 'Фарм: не удалось остановиться, ремонт отменён')
        elseif not r.braked then
            if S.hwTap(VK.DELETE) then r.braked = true end
            r.nextAt = now + 0.35
        else
            r.nextAt = now + 0.1
        end
    elseif st == 'exit' then
        S.rtap(VK.ENTER, now, 0.08)
        r.stage, r.deadline, r.nextAt = 'exit_wait', now + 3.0, now + 0.15
    elseif st == 'exit_wait' then
        if not isCharInAnyCar(PLAYER_PED) then r.stage, r.count, r.nextAt = 'w', 0, now + shRand(0.5, 0.8)
        elseif now > r.deadline then S.finishRepair(now, 'Фарм: не удалось выйти из машины, ремонт отменён')
        else r.nextAt = now + 0.1 end
    elseif st == 'w' then
        local rel = S.rtap(VK.W, now, shRand(0.08, 0.14))
        r.count = r.count + 1
        if r.count >= 6 then r.stage, r.nextAt = 'd', rel + shRand(0.15, 0.3)
        else r.nextAt = rel + shRand(0.12, 0.25) end
    elseif st == 'd' then
        local rel = S.rtap(VK.D, now, shRand(0.08, 0.14))
        r.stage, r.nextAt = 'cmd', rel + shRand(0.3, 0.5)
    elseif st == 'cmd' then
        sampSendChat('/repcar')
        r.stage, r.nextAt = 'enter', now + shRand(1.5, 2.0)
    elseif st == 'enter' then
        S.rtap(VK.ENTER, now, 0.08)
        r.stage, r.deadline, r.nextAt = 'enter_wait', now + 6.0, now + 0.2
    elseif st == 'enter_wait' then
        if isCharInAnyCar(PLAYER_PED) then r.stage, r.nextAt = 'engine', now + shRand(0.7, 1.0)
        elseif now > r.deadline then S.finishRepair(now, 'Фарм: не удалось сесть в машину, ремонт отменён')
        else r.nextAt = now + 0.1 end
    elseif st == 'engine' then
        local rel = S.rtap(VK.N, now, 0.08)
        r.stage, r.nextAt = 'finish', rel + 0.1
    elseif st == 'finish' then
        S.finishRepair(now, 'Фарм: ремонт завершён, продолжаю')
    end
end

function S.parseShard(clean)
    if not clean then return end
    if not clean:find('[Уведомление]', 1, true) or not clean:find('Вы получили осколок', 1, true) then return end
    if not clean:find('Он находится в багажнике вашего авто', 1, true) then return end
    local route, cur, max = clean:match('Маршрута%s*№%s*(%d+)%s+за пробег%s*%((%d+)%s*/%s*(%d+)%s+за сутки%)')
    if not (route and cur) then return end
    local n = tonumber(cur)
    S.shards[route] = { cur = n, max = tonumber(max) or 5, d = os.date('%d.%m.%Y') }
    R.dirty = true
    local now, key = os.clock(), route .. ':' .. n
    if S.lastShard == key and now - S.shT < 2.0 then return end
    S.lastShard, S.shT = key, now
    if n >= 5 then
        tgSend(u8'Получен осколок: 5 из 5. Мой дорогой, суточный лимит закончен')
    elseif n >= 1 then
        tgSend(u8('Получен осколок: ' .. n .. ' из 5'))
    end
end

function S.onChat(text)
    if not text then return end
    local clean = (text:gsub('{%x%x%x%x%x%x}', ''))
    S.parseShard(clean)
    local hit = clean:find(SH_DMG, 1, true)
    if not hit and clean:find(SH_STALL, 1, true) then
        local ok, res, id = pcall(sampGetPlayerIdByCharHandle, PLAYER_PED)
        local nick = ok and res and sampGetPlayerNickname(id) or nil
        hit = (not nick) or clean:find(nick, 1, true) or clean:find((nick:gsub('_', ' ')), 1, true)
    end
    if not hit then return end
    local now = os.clock()
    S.engineBroken = now + 20
    if not S.run then return end
    if now - S.lastTrig < SH_DEDUP or S.rp.active or now < S.repairBlock then return end
    S.lastTrig = now
    S.repairReq = true
end

function S.getAim(x, y)
    local from = (S.target == 'B') and S.A or S.B
    local to   = (S.target == 'B') and S.B or S.A
    local dx, dy = to[1] - from[1], to[2] - from[2]
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return to[1], to[2] end
    local t = ((x - from[1]) * dx + (y - from[2]) * dy) / (len * len)
    t = math.max(0.0, math.min(1.0, t))
    t = math.min(1.0, t + C.g.shLook[0] / len)
    return from[1] + dx * t, from[2] + dy * t
end

function S.driveTick(now)
    local p = (S.target == 'A') and S.A or S.B
    local x, y = getCharCoordinates(PLAYER_PED)
    if getDistanceBetweenCoords2d(x, y, p[1], p[2]) <= C.g.shRadius[0] then
        S.releaseDrive(false)
        S.phase, S.phaseUntil = 'pause', now + C.g.shDelay[0] / 1000
        return
    end
    local pressW, pressA, pressD = true, false, false
    if C.g.shSteer[0] then
        local ax, ay = S.getAim(x, y)
        local want = getHeadingFromVector2d(ax - x, ay - y)
        local diff = (want - getCharHeading(PLAYER_PED) + 180.0) % 360.0 - 180.0
        if diff > C.g.shDead[0] then pressA = true
        elseif diff < -C.g.shDead[0] then pressD = true end
        if math.abs(diff) > 50.0 then pressW = false end
    end
    S.setKey(VK.W, pressW); S.setKey(VK.A, pressA); S.setKey(VK.D, pressD)
    local car, speed = nil, 0.0
    if isCharInAnyCar(PLAYER_PED) then car = storeCarCharIsInNoSave(PLAYER_PED); speed = getCarSpeed(car) end
    local cruise = C.g.shNitroSpd[0] / 3.6
    if pressW and not pressA and not pressD then S.straightSince = S.straightSince or now else S.straightSince = nil end
    if speed >= cruise then S.cruiseLatch = true elseif speed < cruise * 0.85 then S.cruiseLatch = false end
    local nitroOn = C.g.shNitro[0] and car ~= nil and S.straightSince ~= nil and (now - S.straightSince) >= 0.25 and not S.cruiseLatch
    if C.g.shNitroKey[0] == 1 and C.win[0] then nitroOn = false end
    S.setNitro(nitroOn)
    if C.g.shCharge[0] and pressW and car and now > S.grace and now > S.engineBroken and not S.repairing and not S.rp.active then
        if speed < 0.5 or not isCarEngineOn(car) then
            S.stallT = S.stallT or now
            if now - S.stallT >= 2.0 then S.stallT = nil; S.startCharge() end
        else S.stallT = nil end
    else S.stallT = nil end
end

function S.botTick(now)
    if S.rp.active then return end
    if not gameActive() or S.ch.active then S.releaseDrive(false); return end
    if S.phase ~= 'drive' and C.g.shCharge[0] and now > S.grace and now > S.engineBroken and not S.repairing then
        local car = isCharInAnyCar(PLAYER_PED) and storeCarCharIsInNoSave(PLAYER_PED) or nil
        if car and not isCarEngineOn(car) then
            S.turnStallT = S.turnStallT or now
            if now - S.turnStallT >= 1.5 then S.turnStallT = nil; S.startCharge(); return end
        else S.turnStallT = nil end
    else S.turnStallT = nil end
    if S.phase == 'drive' then S.driveTick(now)
    elseif S.phase == 'pause' then
        if now >= S.phaseUntil and S.hwTap(VK.BACK) then
            S.target = (S.target == 'A') and 'B' or 'A'
            S.phase, S.phaseUntil = 'settle', now + 0.6
        end
    elseif S.phase == 'settle' then
        if now >= S.phaseUntil then
            S.grace, S.stallT, S.phase = now + 4, nil, 'drive'
        end
    end
end

function S.start()
    if not S.A or not S.B then msg('Фарм: сначала поставь точки A и B'); return end
    R.act = nil; R.off = ''
    S.turnStallT = nil
    S.run, S.target, S.phase = true, 'B', 'drive'
    S.off = ''
    S.grace, S.stallT = os.clock() + 4, nil
    msg('Фарм осколков запущен')
end

function S.stop(reason)
    if not S.run and not S.ch.active and not S.rp.active then return end
    S.run = false
    S.turnStallT = nil
    S.off = reason or ''
    if S.ch.active then S.stopCharge() end
    if S.rp.pressedVk then S.setKey(S.rp.pressedVk, false); S.rp.pressedVk = nil end
    S.rp.active, S.rp.stage, S.repairing, S.repairReq = false, '', false, false
    S.releaseAll()
    msg('Фарм осколков остановлен' .. (reason and (': ' .. reason) or ''))
end

function S.eat()
    S.releaseDrive(true)
    S.eating = true
    local ok = eatNow()
    S.eating = false
    S.grace, S.stallT = os.clock() + 4, nil
    if not ok and C.g.stopChips[0] then S.stop('закончились чипсы') end
end

function S.drawLine()
    local a, b = S.A, S.B
    if a and b and isPointOnScreen(a[1], a[2], a[3], 0) and isPointOnScreen(b[1], b[2], b[3], 0) then
        local ax, ay = convert3DCoordsToScreen(a[1], a[2], a[3])
        local bx, by = convert3DCoordsToScreen(b[1], b[2], b[3])
        renderDrawLine(ax, ay, bx, by, 2, 0xFF00C8FF)
        renderDrawBox(ax - 5, ay - 5, 10, 10, 0xFF00FF00)
        renderDrawBox(bx - 5, by - 5, 10, 10, 0xFFFF0000)
    end
end

function S.capture(which)
    which = which or 'chargeVk'
    S.listening = which
    wait(400)
    local t0 = os.clock()
    while S.listening and os.clock() - t0 < 10 do
        wait(0)
        if isKeyDown(0x1B) then break end
        for k = 3, 254 do
            if isKeyDown(k) then S[which] = k; S.listening = false; saveCfg(); return end
        end
    end
    S.listening = false
end

function S.loop()
    while true do
        if S.run and R.act then S.stop('включён другой бот') end
        if S.repairReq then S.repairReq = false; if S.run then S.startRepair(os.clock()) end end
        local hasLine = S.A ~= nil and S.B ~= nil
        local busy = S.run or S.ch.active or S.ch.pressedVk ~= nil or S.rp.active or S.rp.pressedVk ~= nil
        local draw = hasLine and (S.run or C.win[0])
        if not busy and not draw then wait(50)
        else
            wait(0)
            if draw then S.drawLine() end
            local now = os.clock()
            if S.run and not S.ch.active and not S.rp.active and not S.repairing and (R.eatReq or needEat()) then
                R.eatReq = false; S.eat()
            end
            if now - S.lastTick >= 0.02 then
                S.lastTick = now
                S.chargeTick(now); S.repairTick(now)
                if S.run then S.botTick(now) end
            end
        end
    end
end

-- ===== Ферма =====
local T_FLAX1, T_FLAX2, T_COTTON, T_IZ = 'Лён', 'Лен', 'Хлопок', 'из'
F.MAX_T, F.BUSY_CD = 30.0, 8.0

-- игрок рядом с грядкой (3D-дистанция до координат грядки) -> грядка в короткий игнор
function F.busy(id, x, y, z)
    local now = os.clock()
    if now - (F.pedsT or -10) > 0.2 then F.pedsT, F.peds = now, getAllChars() end
    local r = C.f.occR[0]
    for i = 1, #F.peds do
        local ped = F.peds[i]
        if ped ~= PLAYER_PED and doesCharExist(ped) and sampGetPlayerIdByCharHandle(ped) then
            local px, py, pz = getCharCoordinates(ped)
            local dx, dy, dz = px - x, py - y, pz - z
            if dx * dx + dy * dy + dz * dz < r * r then
                F.black[id] = now + F.BUSY_CD
                return true
            end
        end
    end
    return false
end

-- общий таймаут на грядку: Space (выход из мини-игры), игнор грядки
function F.timedOut(id)
    if os.clock() - (F.hT or os.clock()) < F.MAX_T then return false end
    tapKey(0x20, 80)
    F.black[id] = os.clock() + 60
    R.st = 'Грядка занимает >30 с - иду к другой'
    return true
end

local function parseBed(id)
    if not sampIs3dTextDefined(id) then return end
    local text, _, x, y, z, _, _, pl, veh = sampGet3dTextInfoById(id)
    if not text or pl ~= 65535 or veh ~= 65535 then return end
    local kind
    if C.f.flax[0] and (text:find(T_FLAX1, 1, true) or text:find(T_FLAX2, 1, true)) then kind = 'flax'
    elseif C.f.cotton[0] and text:find(T_COTTON, 1, true) then kind = 'cotton' end
    if not kind then return end
    local cur = tonumber(text:match('(%d+)%s*' .. T_IZ .. '%s*%d+'))
    if not cur then return end
    return cur, x, y, kind, z
end

local function findNearest()
    local now = os.clock()
    if now - F.cacheT >= 0.3 then
        F.cacheT = now
        local c = {}
        for id = 0, 2047 do
            local cur, x, y, _, z = parseBed(id)
            if cur then c[#c + 1] = { id = id, cur = cur, x = x, y = y, z = z } end
        end
        F.cache = c
    end
    local px, py = getCharCoordinates(PLAYER_PED)
    local best, bd
    for i = 1, #F.cache do
        local b = F.cache[i]
        if b.cur >= 1 and (not F.black[b.id] or now > F.black[b.id]) then
            local d = dist2d(px, py, b.x, b.y)
            if (not bd or d < bd) and not F.busy(b.id, b.x, b.y, b.z) then best, bd = b, d end
        end
    end
    if best then return best.id, best.x, best.y, bd, best.z end
end

local function playMiniGame(id, cur)
    F.hT = (F.hT or os.clock()) + waitFocus()
    tapKey(0x12, 80)
    wait(C.g.startWait[0])
    local beginT = os.clock()
    local started = false
    local t0 = os.clock()
    while alive() and (os.clock() - t0) * 1000 < C.f.gameTime[0] do
        local pz = waitFocus()
        t0 = t0 + pz
        F.hT = (F.hT or os.clock()) + pz
        local now = os.clock()
        local c = parseBed(id)
        if not c or c < cur then
            if R.cefT > beginT then R.cefLearnedF, R.dirty = true, true end
            return true
        end
        if F.timedOut(id) then return 'timeout' end
        if R.cefT > beginT then started = true end
        if C.f.startChk[0] and R.cefLearnedF and not started and now - beginT > C.f.startSec[0] then
            return 'nostart'
        end
        if clickLMB() then
            wait(C.f.clickInt[0] + math.random(0, C.f.clickJit[0]))
        else
            t0 = t0 + 0.1
            wait(100)
        end
    end
    local c = parseBed(id)
    if not c or c < cur then return true end
    wait(300)
    return false
end

local function harvestBed(id)
    local fails = 0
    F.hT = os.clock()
    while alive() do
        local cur, x, y = parseBed(id)
        if not cur or cur < 1 then return true end
        if F.timedOut(id) then return false end
        local px, py = getCharCoordinates(PLAYER_PED)
        if dist2d(px, py, x, y) > C.f.pick[0] + 0.4 then
            R.st = 'Подхожу к грядке'
            walkTo(x, y, C.f.pick[0], 12, nil, nil, 1.0)
        end
        moveFwd(false)
        local t0 = os.clock()
        while alive() and smoothLookAt(x, y) > 0.5 and os.clock() - t0 < 0.3 do wait(0) end
        R.st = ('Мини-игра: %d из 10'):format(cur)
        local res = playMiniGame(id, cur)
        if res == true then
            fails = 0
            wait(C.g.delayHit[0])
        elseif res == 'timeout' then
            return false
        elseif res == 'nostart' then
            F.black[id] = os.clock() + 30
            R.st = 'Мини-игра не началась - иду к другой грядке'
            return false
        else
            fails = fails + 1
            if fails >= 3 then F.black[id] = os.clock() + 60 return false end
        end
    end
    return false
end

-- ===== Ферма: призыв миньонов (скин-наследник дома) =====
local function captureMinionPos()
    R.mnBinding = true
    C.win[0] = false
    msg('Миньоны: откройте меню на U, наведите курсор на "Позвать двойников" и нажмите Ctrl (15 с)')
    wait(400)
    local t0 = os.clock()
    while os.clock() - t0 < 15 do
        wait(0)
        if isKeyDown(0x11) then
            local h = user32.GetForegroundWindow()
            local p = ffi.new('RB_POINT[1]')
            if h ~= nil and user32.GetCursorPos(p) ~= 0 and user32.ScreenToClient(h, p) ~= 0 then
                C.f.mnX[0], C.f.mnY[0] = p[0].x, p[0].y
                R.dirty = true; saveCfg()
                msg(('Позиция кнопки сохранена: X=%d Y=%d'):format(p[0].x, p[0].y))
            else
                msg('Не удалось прочитать позицию курсора')
            end
            break
        end
    end
    R.mnBinding = false
    C.win[0] = true
end

local function minionDue()
    if not C.f.skin[0] then return false end
    local now = os.clock()
    return now >= R.minionRetry and now - R.minionAt >= C.f.mnCd[0]
end

local function summonMinions()
    if C.f.mnX[0] <= 0 and C.f.mnY[0] <= 0 then
        R.minionRetry = os.clock() + 60
        msg('Миньоны: не задана позиция кнопки "Позвать двойников" (Ферма - Призыв миньонов)')
        return false
    end
    if C.win[0] then
        R.st = 'Закройте меню /rfbot - призыв миньонов ждёт'
        R.minionRetry = os.clock() + 5
        return false
    end
    moveFwd(false)
    R.st = 'Миньоны: открываю меню (U)'
    if not tapKey(0x55, 80) then R.minionRetry = os.clock() + 10 return false end
    wait(C.f.mnOpen[0])
    R.st = 'Миньоны: жму "Позвать двойников"'
    local h = user32.GetForegroundWindow()
    local p = ffi.new('RB_POINT[1]')
    p[0].x, p[0].y = C.f.mnX[0], C.f.mnY[0]
    if h ~= nil and user32.ClientToScreen(h, p) ~= 0 then
        user32.SetCursorPos(p[0].x + 3, p[0].y + 3)
        wait(60)
        user32.SetCursorPos(p[0].x, p[0].y)
        wait(120)
    end
    if not clickLMB() then
        tapKey(0x1B, 60)
        R.minionRetry = os.clock() + 10
        return false
    end
    R.minionAt = os.clock()
    R.st = 'Миньоны: жду появления'
    wait(math.random(1500, 2000))
    if C.f.mnEsc[0] then tapKey(0x1B, 60); wait(200) end
    return true
end

local function farmStep()
    local id, x, y, d, z = findNearest()
    if id then
        R.st = ('Иду к грядке (%.1f м)'):format(d)
        local taken = false
        walkTo(x, y, C.f.pick[0], 20, function() taken = F.busy(id, x, y, z) return taken end, nil, 1.0)
        if alive() and not taken then harvestBed(id) end
    else
        R.st = 'Грядок рядом нет'
        moveFwd(false)
        wait(500)
    end
end

-- ===== Шахта: жилы =====
local ORE1, ORE2 = 'Месторождение', 'Добыча'
local function isOreText(t)
    return type(t) == 'string' and t:find(ORE1, 1, true) ~= nil and t:find(ORE2, 1, true) ~= nil
end

local function learnSpot(x, y, z)
    for i = 1, #M.spots do
        local s = M.spots[i]
        if math.abs(s[1] - x) < 1.2 and math.abs(s[2] - y) < 1.2 then return end
    end
    if #M.spots >= 200 then return end
    M.spots[#M.spots + 1] = { x, y, z }
    R.dirty = true
end

local function nearPeds()
    local now = os.clock()
    if now - M.pedsT > 0.2 then M.pedsT = now; M.peds = getAllChars() end
    return M.peds
end

local function occupied(x, y, z)
    local r, list = C.m.occR[0], nearPeds()
    for i = 1, #list do
        local ped = list[i]
        if ped ~= PLAYER_PED then
            local px, py, pz = getCharCoordinates(ped)
            local dx, dy = px - x, py - y
            if dx * dx + dy * dy < r * r and math.abs(pz - z) < 2.5 and getCharSpeed(ped) < 1.5 then return true end
        end
    end
    return false
end

local function pickOre()
    local now = os.clock()
    local px, py = getCharCoordinates(PLAYER_PED)
    local best, bd
    for id, o in pairs(M.ores) do
        if now - o.t >= C.m.seeDelay[0] and (not M.black[id] or now > M.black[id]) and not nearChs(o.x, o.y, o.z) then
            local d = dist2d(px, py, o.x, o.y)
            if not bd or d < bd then
                if occupied(o.x, o.y, o.z) then M.black[id] = now + 6
                else best, bd = id, d end
            end
        end
    end
    return best, bd
end

local function oreAlive(id)
    local o = M.ores[id]
    if o then return o.x, o.y, o.z end
end

-- Расколотая жила: объект удаляется, но 3D-текст остаётся - "жила есть" = объект жив ИЛИ рядом 3D-текст жилы
local function oreLabelNear(x, y)
    local now = os.clock()
    if now - M.labelT < 0.5 then return M.labelRes end
    M.labelT, M.labelRes = now, false
    for id = 0, 2047 do
        if sampIs3dTextDefined(id) then
            local text, _, lx, ly = sampGet3dTextInfoById(id)
            if isOreText(text) and math.abs(lx - x) < 2.5 and math.abs(ly - y) < 2.5 then
                M.labelRes = true
                break
            end
        end
    end
    return M.labelRes
end

local function oreStillThere(id, o)
    return oreAlive(id) ~= nil or oreLabelNear(o.x, o.y)
end

local function inAir()
    local ok, r = pcall(isCharInAir, PLAYER_PED)
    return ok and r and true or false
end

-- ===== CRACKED VEIN: top-priority state (M.crack = locked vein, M.crackPend = unverified candidate) =====
local function crackLabelAt(x, y)
    for id = 0, 2047 do
        if sampIs3dTextDefined(id) then
            local text, _, lx, ly = sampGet3dTextInfoById(id)
            if isOreText(text) and math.abs(lx - x) < 2.5 and math.abs(ly - y) < 2.5 then return true end
        end
    end
    return false
end

local function crackSet(x, y, z)
    if M.crack and dist2d(M.crack.x, M.crack.y, x, y) < 2.5 then return end
    M.crack = { x = x, y = y, z = z, t = os.clock() }
end

-- true = a cracked vein is locked (call from every loop that must be interrupted)
local function crackPoll()
    local p = M.crackPend
    if p and not M.crackBusy then
        local now = os.clock()
        if now - p.t > 2.0 then
            M.crackPend = nil
        elseif now - p.t >= 0.2 and now >= (p.nx or 0) then
            p.nx = now + 0.2
            if crackLabelAt(p.x, p.y) then
                M.crackPend = nil
                crackSet(p.x, p.y, p.z)
            end
        end
    end
    return M.crack ~= nil
end

local function stepBack(sec)
    local t0 = os.clock()
    while alive() and os.clock() - t0 < sec do
        wait(0)
        setGameKeyState(1, 255)
        if C.g.run[0] then setGameKeyState(16, 0) end
    end
    setGameKeyState(1, 0)
end

local function stairFor(x, y, z, px, py, pz)
    for i = 1, #M.stairs do
        local s = M.stairs[i]
        if z - pz > 1.4 and dist2d(x, y, s[4], s[5]) < 7 and math.abs(z - s[6]) < 2.5 then return s, true end
        if pz - z > 1.4 and dist2d(px, py, s[4], s[5]) < 7 and math.abs(pz - s[6]) < 2.5 then return s, false end
    end
end

local function route(x, y, z, chk)
    local px, py, pz = getCharCoordinates(PLAYER_PED)
    local s, up = stairFor(x, y, z, px, py, pz)
    if s then
        local ax, ay, bx, by
        if up then ax, ay, bx, by = s[1], s[2], s[4], s[5]
        else ax, ay, bx, by = s[4], s[5], s[1], s[2] end
        R.st = up and 'Иду к лестнице' or 'Спускаюсь по лестнице'
        if not walkTo(ax, ay, 1.0, 15, chk) then return false end
        if not walkTo(bx, by, 1.0, 10, chk) then return false end
    end
    R.st = 'Иду к жиле'
    return walkTo(x, y, C.m.pick[0], 20, chk, z)
end

local function mineOre(id, o, again)
    local ox, oy = o.x, o.y
    moveFwd(false)
    M.jumpUntil = 0; jumpTick(os.clock())
    local t0 = os.clock()
    while alive() and inAir() and os.clock() - t0 < 1.5 do wait(0) end
    t0 = os.clock()
    while alive() and smoothLookAt(ox, oy) > 0.25 and os.clock() - t0 < 0.8 do wait(0) end

    if C.m.useAlt[0] then
        waitFocus()
        tapKey(0x12, 80)
        wait(C.g.startWait[0])
    end

    local startLoot = R.lootT
    local goneLimit = again and 4.0 or 1.0
    local clicks, badAt = 0, nil
    local lootSeen, goneAt, farAt
    local beginT = os.clock()
    local started = false
    local function done(res)
        return res
    end
    t0 = os.clock()
    while alive() and (os.clock() - t0) * 1000 < C.m.gameTime[0] do
        t0 = t0 + waitFocus()
        local now = os.clock()
        if not M.crackBusy and crackPoll() then moveFwd(false) return done('crack') end -- NEW: cracked vein cancels normal mining
        if R.lootT > startLoot then
            lootSeen = lootSeen or now
            if now - lootSeen > 0.7 then
                if R.cefT > beginT then R.cefLearned, R.dirty = true, true end
                return done('loot')
            end
        end
        if R.cefT > beginT then started = true end
        if C.m.startChk[0] and R.cefLearned and not started and R.lootT <= startLoot
           and now - beginT > C.m.startSec[0] then
            return done('nostart')
        end
        local mx, my, mz = getCharCoordinates(PLAYER_PED)
        if dist2d(mx, my, ox, oy) > C.m.pick[0] + 2.0 then
            farAt = farAt or now
            if now - farAt > 0.8 then return done('left') end
        else
            farAt = nil
        end
        if not oreStillThere(id, o) then
            goneAt = goneAt or now
            if R.lootT <= startLoot and now - goneAt > goneLimit then return done('gone') end
        else
            goneAt = nil
        end
        local aimDiff = smoothLookAt(ox, oy)
        local canHit = not inAir() and aimDiff < 0.35 and math.abs((o.z or mz) - mz) < 3.0
        local noClick = R.lootT > startLoot or goneAt ~= nil or farAt ~= nil
        if noClick then
            wait(30)
        elseif not canHit then
            badAt = badAt or now
            if now - badAt > 2.5 then return done('fail') end
            wait(0)
        elseif clickLMB() then
            badAt = nil
            clicks = clicks + 1
            wait(C.m.clickInt[0] + math.random(0, C.m.clickJit[0]))
        else
            t0 = t0 + 0.1
            wait(100)
        end
    end
    if R.lootT > startLoot then return done('loot') end
    return done('fail')
end

-- back = true: face the vein and walk backward until dist away; back = false: walk forward until dist.
-- Anti-stuck: coordinates unchanged for 0.5s -> jump, return 'stuck'. Returns 'ok' / 'stuck' / 'timeout'
local function crackMove(x, y, back, dist, maxT)
    local t0 = os.clock()
    local nextChk = t0 + 0.5
    local sx, sy = getCharCoordinates(PLAYER_PED)
    local res = 'timeout'
    while alive() and os.clock() - t0 < maxT do
        wait(0)
        local p = waitFocus()
        if p > 0 then t0 = t0 + p; nextChk = os.clock() + 0.5 end
        local now = os.clock()
        local px, py = getCharCoordinates(PLAYER_PED)
        local d = dist2d(px, py, x, y)
        if back then
            if d >= dist then res = 'ok' break end
            smoothLookAt(x, y)
            setGameKeyState(1, 255)
            if C.g.run[0] then setGameKeyState(16, 0) end
        else
            if d <= dist then res = 'ok' break end
            local diff = smoothLookAt(x, y)
            moveFwd(diff < 0.8)
        end
        jumpTick(now)
        if now >= nextChk then
            nextChk = now + 0.5
            if dist2d(px, py, sx, sy) < 0.08 then
                if not back and d <= dist + 1.0 then res = 'ok' break end -- pressed against the vein = arrived
                jumpPress(now)
                res = 'stuck'
                break
            end
            sx, sy = px, py
        end
    end
    moveFwd(false)
    setGameKeyState(1, 0)
    return res
end

-- Cracked vein: step back -> forward -> mine, repeat until the vein is gone. Blocks normal mining.
local function crackLock()
    local c = M.crack
    if not c then return end
    M.crackBusy = true
    moveFwd(false); strafeSet(0); M.jumpUntil = 0; jumpTick(os.clock())
    local o = { x = c.x, y = c.y, z = c.z, t = os.clock() }
    local startT, goneAt = os.clock(), nil
    local pick = C.m.pick[0]
    while alive() and M.crack == c and os.clock() - startT < 90 do
        local now = os.clock()
        if not crackLabelAt(c.x, c.y) then
            goneAt = goneAt or now
            if now - goneAt > 1.5 then break end
        else
            goneAt = nil
        end
        -- 1) step slightly back
        R.st = 'Расколотая жила - отхожу'
        crackMove(c.x, c.y, true, pick + 0.8, 0.6)
        -- 2) immediately forward; stuck -> jump + keep stepping back + re-approach
        local tries = 0
        while alive() do
            R.st = 'Расколотая жила - подхожу'
            local r = crackMove(c.x, c.y, false, pick, 4)
            if r ~= 'stuck' or tries >= 6 then break end
            tries = tries + 1
            R.st = 'Расколотая жила - застрял, прыжок и назад'
            local px, py = getCharCoordinates(PLAYER_PED)
            crackMove(c.x, c.y, true, dist2d(px, py, c.x, c.y) + 0.8, 0.5)
        end
        -- 3) mine
        if alive() and M.crack == c then
            R.st = 'Расколотая жила - добываю'
            mineOre('crack', o, true)
        end
    end
    moveFwd(false); strafeSet(0)
    M.jumpUntil = 0; jumpTick(os.clock())
    if M.crack == c then M.crack = nil end
    M.crackBusy = false
end

local function gatherOre(id)
    local o = M.ores[id]
    if not o then return end
    local abort
    local function chk()
        if not M.crackBusy and crackPoll() then abort = 'crack' return true end -- NEW: cancel walking
        local x, y, z = oreAlive(id)
        if not x then abort = 'gone' return true end
        if occupied(x, y, z) then abort = 'busy' return true end
        return false
    end
    local ok = route(o.x, o.y, o.z, chk)
    if not alive() then return end
    if abort then
        if abort == 'busy' then M.black[id] = os.clock() + 8 end
        return -- 'crack': no blacklist, mineStep picks it up
    end
    if not ok then M.black[id] = os.clock() + 30 return end

    local reps, fails = 0, 0
    while alive() do
        R.st = 'Добываю жилу'
        local res = mineOre(id, o, reps > 0)
        if res == 'crack' then
            break
        elseif res == 'loot' then
            fails = 0; M.fail = 0
            wait(C.g.delayHit[0])
            if oreStillThere(id, o) then
                crackSet(o.x, o.y, o.z)          -- cracked vein: hand over to crackLock
            else
                M.black[id] = os.clock() + 15
            end
            break
        elseif res == 'left' then
            M.black[id] = os.clock() + 10
            break
        elseif res == 'nostart' then
            M.black[id] = os.clock() + 30
            R.st = 'Мини-игра не началась - иду к другой жиле'
            break
        elseif res == 'fail' and reps > 0 then
            M.black[id] = os.clock() + 20
            break
        elseif res == 'fail' then
            fails = fails + 1
            M.fail = M.fail + 1
            stepBack(0.5)
            if fails >= 2 then M.black[id] = os.clock() + 60 break end
            if not walkTo(o.x, o.y, C.m.pick[0], 8, chk, o.z) then
                if not M.crack then M.black[id] = os.clock() + 30 end
                break
            end
        else
            break
        end
    end
    if M.fail >= 3 then
        M.fail = 0
        M.black[id] = os.clock() + 60
        R.st = 'Бью впустую - сбрасываю состояние'
        wait(500)
    end
end

local function rndPoint()
    local px, py, pz = getCharCoordinates(PLAYER_PED)
    local n1, n2 = #M.spots, #M.wp
    if n1 + n2 > 0 and math.random() < 0.65 then
        for _ = 1, 6 do
            local i = math.random(n1 + n2)
            local s = i <= n1 and M.spots[i] or M.wp[i - n1]
            if dist2d(px, py, s[1], s[2]) > 4 then return s[1], s[2], s[3] end
        end
    end
    for _ = 1, 6 do
        local a = math.random() * 2 * math.pi
        local r = 3 + math.random() * math.max(1, C.m.wanderR[0] - 3)
        local x, y = M.anchor.x + math.cos(a) * r, M.anchor.y + math.sin(a) * r
        if not ray(px, py, pz - 0.55, x, y, pz - 0.55) then return x, y, pz end
    end
    local a = math.random() * 2 * math.pi
    return px + math.cos(a) * 4, py + math.sin(a) * 4, pz
end

local function idle()
    if not C.m.wander[0] then
        R.st = 'Жду жилы (прогулка выключена)'
        wait(150)
        return
    end
    R.st = 'Жил нет, прогуливаюсь'
    local x, y, z = rndPoint()
    walkTo(x, y, 1.5, 18, function() return crackPoll() or pickOre() ~= nil end, z) -- NEW: crack interrupts
    if not alive() then return end
    if not M.crack and pickOre() == nil and math.random() < 0.7 then
        R.st = 'Жду появления жил'
        local w = C.m.waitMin[0] + math.random() * math.max(0, C.m.waitMax[0] - C.m.waitMin[0])
        local t0 = os.clock()
        while alive() and os.clock() - t0 < w do
            wait(100)
            t0 = t0 + waitFocus()
            if crackPoll() or pickOre() ~= nil then break end
        end
    end
end

local function mineStep()
    if crackPoll() then crackLock() return end   -- 100% priority over normal mining
    local id = pickOre()
    if id then gatherOre(id) else idle() end
end

-- ===== Telegram: меню (inline), обработка =====
local function btn(t, d) return { text = t, callback_data = d } end

local function resText(b)
    local t = { u8('Ресурсы - ' .. NAME[b] .. ' (всего / за сессию):\n') }
    for _, r in ipairs(RES[b]) do
        t[#t + 1] = u8(('%s: %d (+%d)'):format(r[2], STATS[b][r[1]], SESS[b][r[1]]))
    end
    return table.concat(t, '\n')
end

local function statusText(b)
    return u8(('%s: %s\nСтатус: %s\nAnti-Admin: %s\nАвто-еда: %s%s\nFPS: %d%s'):format(
        NAME[b], R.act == b and 'ВКЛ' or 'ВЫКЛ', R.st,
        C.g.anti[0] and 'ВКЛ' or 'ВЫКЛ', C.g.eat[0] and 'ВКЛ' or 'ВЫКЛ',
        R.hunger and (' (еда: ' .. R.hunger .. ')') or '', R.fps,
        b == 'm' and ('\nЖил в поле зрения: ' .. M.nOres) or '')) .. '\n' .. os.date('%H:%M:%S')
end

local function shardStatus()
    local st
    if S.run then
        if S.rp.active then st = E.warn .. ' ' .. u8('Авторемонт двигателя (/repcar), этап: ' .. S.rp.stage)
        elseif S.eating then st = u8'Пауза: авто-еда (/eat)'
        elseif S.ch.active then st = u8('Автозарядка: ' .. S.ch.count .. '/' .. SH_TOTAL .. (S.ch.stage == 'brake' and ' (торможу)' or ''))
        elseif S.phase == 'drive' then st = u8('Еду к точке ' .. S.target)
        else st = u8('Достиг точки ' .. S.target .. ', разворот') end
    elseif S.off:lower():find('админ', 1, true) then st = u8'Пауза: Anti-Admin (написал админ)'
    elseif S.off:lower():find('чипс', 1, true) then st = u8'Остановлен: закончились чипсы (авто-еда)'
    elseif S.off ~= '' then st = u8('Остановлен: ' .. S.off)
    else st = u8'Простой' end
    return E.gem .. ' ' .. u8('Фарм осколки: ' .. (S.run and 'ВКЛ' or 'ВЫКЛ') .. '\nСтатус: ') .. st .. u8(('\nAnti-Admin: %s\nАвто-еда: %s%s\nFPS: %d'):format(
        C.g.anti[0] and 'ВКЛ' or 'ВЫКЛ', C.g.eat[0] and 'ВКЛ' or 'ВЫКЛ', R.hunger and (' (еда: ' .. R.hunger .. ')') or '', R.fps)) .. '\n' .. os.date('%H:%M:%S')
end

local function shardRes()
    local keys = {}
    for k in pairs(S.shards) do if tonumber(k) then keys[#keys + 1] = tonumber(k) end end
    table.sort(keys)
    if #keys == 0 then return u8'Данных по осколкам пока нет: сообщения «Вы получили осколок Маршрута» ещё не приходили.' end
    local today, t = os.date('%d.%m.%Y'), { E.gem .. ' ' .. u8'Осколки по маршрутам:' }
    for _, k in ipairs(keys) do
        local v = S.shards[tostring(k)]
        if type(v) == 'table' then
            t[#t + 1] = u8(('Маршрут №%d — осколков нафармлено: %d/%d%s'):format(k, v.cur or 0, v.max or 5, (v.d and v.d ~= today) and (' (на ' .. v.d .. ')') or ''))
        end
    end
    return table.concat(t, '\n')
end

local function shardAction(c)
    if c == 'on' then
        if not (S.A and S.B) then return E.warn .. ' ' .. u8'Точки A и B не заданы (меню /rfbot -> Фарм осколки)' end
        S.start(); return E.ok .. ' ' .. u8'Фарм осколков включён'
    elseif c == 'off' then S.stop('Telegram'); return E.stop .. ' ' .. u8'Фарм осколков выключен'
    elseif c == 'res' then return shardRes() end
end

local function screen(k, note)
    if k == 'main' then
        return u8('Панель управления\nАктивен: ' .. (NAME[R.act] or (S.run and 'Фарм осколки') or 'никто')) .. '\n' .. os.date('%H:%M:%S'), { inline_keyboard = {
            { btn(E.leaf .. ' ' .. u8(NAME.f), 'm:f'), btn(E.pick .. ' ' .. u8(NAME.m), 'm:m') },
            { btn(E.gem .. ' ' .. u8'Фарм осколки', 'm:sh') },
            { btn(E.shield .. ' Anti-Admin', 'm:a'), btn(E.stop .. ' ' .. u8'Стоп всё', 'x:off') },
        } }
    elseif k == 'sh' then
        return (note and (note .. '\n\n') or '') .. shardStatus(), { inline_keyboard = {
            { btn(E.play .. ' ' .. u8'Включить', 'h:on'), btn(E.stop .. ' ' .. u8'Выключить', 'h:off') },
            { btn(E.chart .. ' ' .. u8'Ресурсы', 'h:res'), btn(E.pin .. ' ' .. u8'Статус', 'h:stat') },
            { btn('<< ' .. u8'Назад', 'm:main') },
        } }
    elseif k == 'a' then
        local last = R.adminMsg ~= '' and (u8'\n\nПоследнее сообщение админа:\n' .. u8(R.adminMsg)) or ''
        return E.shield .. ' Anti-Admin: ' .. (C.g.anti[0] and u8'ВКЛ' or u8'ВЫКЛ') .. last .. '\n' .. os.date('%H:%M:%S'), { inline_keyboard = {
            { btn(u8'Включить', 'a:on'), btn(u8'Выключить', 'a:off') },
            { btn(E.pen .. ' ' .. u8'Ответить', 'a:reply') },
            { btn('<< ' .. u8'Назад', 'm:main') },
        } }
    end
    local p = 's:' .. k .. ':'
    return (note and (note .. '\n\n') or '') .. statusText(k), { inline_keyboard = {
        { btn(E.chart .. ' ' .. u8'Ресурсы', p .. 'res'), btn(E.pin .. ' ' .. u8'Статус', p .. 'stat') },
        { btn(E.play .. ' ' .. u8'Включить', p .. 'on'), btn(E.stop .. ' ' .. u8'Выключить', p .. 'off') },
        { btn(E.tea .. ' ' .. u8'Использовать чай', p .. 'tea') },
        { btn('<< ' .. u8'Назад', 'm:main') },
    } }
end

local function botAction(b, c)
    if c == 'on' then if S.run then S.stop('включён другой бот') end; R.act = b; return E.ok .. ' ' .. u8(NAME[b] .. ' включена')
    elseif c == 'off' then
        if R.act == b then R.act = nil; R.off = '' end
        return E.stop .. ' ' .. u8(NAME[b] .. ' выключена')
    elseif c == 'tea' then
        if R.teaKey == 0 then return E.warn .. ' ' .. u8'Клавиша чая не назначена (меню /rfbot)' end
        requestTea()
        return E.ok .. ' ' .. u8'Использую чай'
    elseif c == 'res' then return resText(b) end
end

local function onCallback(cq)
    tgCall('answerCallbackQuery', { callback_query_id = tostring(cq.id) })
    local chat, m = ffi.string(C.chat), cq.message
    if not m or chat == '' or tostring(m.chat.id) ~= chat then return end
    local a, b, c = (cq.data or ''):match('^(%w+):(%w+):?(%w*)')
    local text, kb
    if a == 'm' then text, kb = screen(b)
    elseif a == 's' and RES[b] then text, kb = screen(b, botAction(b, c))
    elseif a == 'h' then text, kb = screen('sh', shardAction(b))
    elseif a == 'x' then R.act = nil; R.off = 'Остановлено из Telegram'; S.stop('Telegram'); text, kb = screen('main')
    elseif a == 'a' then
        if b == 'reply' then
            R.awaiting = true
            tgSend(u8'Напишите ответ следующим сообщением, он уйдёт в игру. /cancel - отмена.')
            return
        end
        C.g.anti[0] = (b == 'on')
        saveCfg()
        text, kb = screen('a')
    end
    if text then tgEdit(chat, m.message_id, text, kb) end
end

local function onMessage(m)
    local chat, cid, t = ffi.string(C.chat), tostring(m.chat.id), m.text
    if chat == '' or cid ~= chat then
        if t:find('^/start') then
            tgSend(u8'Ваш Chat ID: ' .. cid .. u8'\nВпишите его в меню скрипта (/rfbot -> Настройки) и сохраните.', nil, cid)
        end
        return
    end
    if t:find('^/start') then
        local x, k = screen('main')
        tgSend(x, k)
    elseif t:find('^/cancel') then
        R.awaiting = false
        tgSend(u8'Отменено')
    elseif R.awaiting then
        R.awaiting = false
        local out = ((ffi.string(C.pref):gsub('{id}', R.adminId)) .. u8:decode(t)):sub(1, 140)
        sampSendChat(out)
        tgSend(E.ok .. ' ' .. u8'Отправлено в игру: ' .. t)
    end
end

local function handleUpdate(u)
    if u.callback_query then onCallback(u.callback_query)
    elseif u.message and u.message.text then onMessage(u.message) end
end

local function pollTg()
    if os.clock() < TG.backoff then return end
    if TG.polling and os.clock() - TG.pollAt < 40 then return end
    TG.polling, TG.pollAt = true, os.clock()
    tgCall('getUpdates', {
        timeout = TG.first and '0' or '20',
        offset = TG.offset and tostring(TG.offset) or '-1',
        allowed_updates = encodeJson({ 'message', 'callback_query' }),
    }, function(t)
        TG.polling = false
        if not t or not t.ok or type(t.result) ~= 'table' then
            TG.backoff = math.max(TG.backoff, os.clock() + 3)
            return
        end
        for _, u in ipairs(t.result) do
            TG.offset = u.update_id + 1
            if not TG.first then pcall(handleUpdate, u) end
        end
        TG.first = false
    end)
end

-- ===== Единые обработчики samp.events =====
local NOCHIPS_U8 = u8'нет пачки чипсов'
local QO, QC = '["\171\147\148]', '["\187\147\148]'

local function readCef(bs)
    raknetBitStreamResetReadPointer(bs)
    raknetBitStreamIgnoreBits(bs, 8)
    if raknetBitStreamReadInt8(bs) ~= 17 then return end
    raknetBitStreamIgnoreBits(bs, 32)
    local length = raknetBitStreamReadInt16(bs)
    local encoded = raknetBitStreamReadInt8(bs)
    if length <= 0 or length > 20000 then return end
    if encoded ~= 0 then return raknetBitStreamDecodeString(bs, length + encoded) end
    return raknetBitStreamReadString(bs, length)
end

local function parseHunger(str)
    local l = str:lower()
    local keys = { 'hunger', 'satiety', u8'голод' }
    for i = 1, #keys do
        local gap, num = ((i == 3) and str or l):match(keys[i] .. '([^%d]*)(%d+)')
        if gap and #gap <= 14 then
            local v = tonumber(num)
            if v and v <= 100 then R.hunger, R.hungerT = v, os.clock() return end
        end
    end
end

function sampev.onReceivePacket(id, bs)
    if id ~= 220 then return end
    R.cefT = os.clock()
    if not C.g.eat[0] then return end
    local pos = raknetBitStreamGetReadOffset(bs)
    local ok, str = pcall(readCef, bs)
    raknetBitStreamSetReadOffset(bs, pos)
    if not (ok and str) then return end
    if C.g.eat[0] then
        if str:find(NOCHIPS_U8, 1, true) then R.noChips = true end
        parseHunger(str)
    end
end

local function onInventoryAdd(text)
    local name = text:match('Добавлено в инвентарь:%s*предмет%s*' .. QO .. '(.-)' .. QC)
    if not name then return end
    local n = tonumber(text:match('(%d+)%s*шт')) or 1
    for i = 1, #ITEMS do
        local it = ITEMS[i]
        if name:find(it[1], 1, true) then
            addRes(it[2], it[3], n)
            if it[2] == 'm' then R.lootT = os.clock() end
            return
        end
    end
end

local function myNick()
    local ok, id = sampGetPlayerIdByCharHandle(PLAYER_PED)
    if ok then return sampGetPlayerNickname(id) or '' end
    return ''
end

local IGNORE_TAGS = { '[VIP ADV]', '[PREMIUM]', '[FOREVER]' }
local function adminLine(text)
    local clean = (text:gsub('{%x%x%x%x%x%x}', ''))
    clean = (clean:gsub('^%s*%[%d+:%d+:%d+%]%s*', ''))
    for i = 1, #IGNORE_TAGS do
        if clean:find(IGNORE_TAGS[i], 1, true) then return end
    end
    local s, _, aid = clean:find('Администратор%s+[^%[%]\r\n]-%[(%d+)%]')
    if not s then return end
    if clean:sub(1, s - 1):find(':', 1, true) then return end
    return clean, aid
end

local lastAdmin = { t = 0, text = '' }
local function onAdmin(clean, aid)
    R.adminMsg, R.adminId = clean, aid or ''
    local paused = false
    if C.g.pause[0] and R.act then
        R.off = 'Пауза: написал админ'
        R.act = nil
        paused = true
    end
    if C.g.pause[0] and S.run then
        S.stop('пауза: написал админ')
        R.off = 'Пауза: написал админ'
        paused = true
    end
    msg('Написал администратор! ' .. (paused and 'Бот на паузе.' or ''))
    tgSend(E.warn .. ' ' .. u8'ВАМ НАПИСАЛ АДМИНИСТРАТОР' .. '\n\n' .. u8(clean) ..
        (paused and u8'\n\nБот поставлен на паузу.' or ''),
        { inline_keyboard = { { btn(E.pen .. ' ' .. u8'Ответить', 'a:reply') } } })
end

function sampev.onServerMessage(color, text)
    S.onChat(text)
    if text:find('Добавлено в инвентарь', 1, true) then onInventoryAdd(text) end
    if C.g.eat[0] and text:find('нет пачки чипсов', 1, true) then R.noChips = true end
    if C.g.anti[0] then
        local clean, aid = adminLine(text)
        if clean then
            local nick = myNick()
            if not C.g.onlyMe[0] or (nick ~= '' and clean:find(nick, 1, true)) then
                if clean ~= lastAdmin.text or os.clock() - lastAdmin.t > 3 then
                    lastAdmin.text, lastAdmin.t = clean, os.clock()
                    onAdmin(clean, aid)
                end
            end
        end
    end
end

function sampev.onCreateObject(id, data)
    if type(data) ~= 'table' or not data.position or not data.position.x then return end
    local m, x, y, z = data.modelId, data.position.x, data.position.y, data.position.z
    M.trk[id] = { m, x, y, z }
    if M.models[m] then
        local key = 'o' .. id
        local o = M.ores[key]
        if o then o.x, o.y, o.z = x, y, z
        else
            M.ores[key] = { x = x, y = y, z = z, t = os.clock() }
            learnSpot(x, y, z)
        end
    end
end

function sampev.onDestroyObject(id)
    local o = M.trk[id]
    M.trk[id] = nil
    if o and M.models[o[1]] then
        M.ores['o' .. id] = nil
        -- object vanished: if the 3D label stays -> cracked vein (verified in crackPoll)
        M.crackPend = { x = o[2], y = o[3], z = o[4], t = os.clock() }
    end
end

-- ===== Основной цикл =====
local function botLoop()
    local was
    while true do
        local me = R.act
        R.cur = me
        if not me then
            if was then
                moveFwd(false); setGameKeyState(14, 0)
                was = nil
                R.st = R.off ~= '' and R.off or 'Выключено'
            end
            wait(150)
        elseif isCharInAnyCar(PLAYER_PED) then
            R.st = 'Вы в транспорте'
            wait(300)
        else
            if was ~= me then
                if was then moveFwd(false); setGameKeyState(14, 0) end
                if me == 'm' then M.anchor.x, M.anchor.y, M.anchor.z = getCharCoordinates(PLAYER_PED) end
                was = me
            end
            R.off = ''
            waitFocus()
            if R.eatReq or needEat() then
                R.eatReq = false
                eatNow()
            end
            if alive() and (R.teaReq or teaDue()) then
                local src = R.teaReq and 'manual' or 'timer'
                R.teaReq = false
                useTea(src)
            end
            if alive() and me == 'f' and (R.minionReq or minionDue()) then
                R.minionReq = false
                summonMinions()
            end
            if alive() then
                if me == 'f' then farmStep() else mineStep() end
            end
            wait(0)
        end
    end
end

-- ===== Интерфейс =====
local UI = { tab = 1, anim = {}, v = {}, u = {}, pc = 0, vc = 0, k = {}, vc2 = {}, u32c = {}, vn = 0 }
-- кэш ImVec2 для константных размеров (без выделений в кадре)
function UI.vec(x, y)
    local row = UI.vc2[x]
    if not row then row = {}; UI.vc2[x] = row end
    local v = row[y]
    if not v then v = imgui.ImVec2(x, y); row[y] = v end
    return v
end
UI.p = {
    win = 0x131A22, bd = 0x232E3C, bd2 = 0x2C3A4B, card = 0x18222D, bar = 0x161F29,
    row = 0x1F2B38, rowhi = 0x26364A, rowhl = 0x1B2F3F, hdr = 0x1F2B38, hdrh = 0x26374A, hdra = 0x2D4259,
    acc = 0x229ED9, accbg = 0x1D3549, accbgh = 0x234259, accbga = 0x2A4F6B, accbd = 0x1F6F9A,
    cyan = 0x1FB8D8, cyanh = 0x4FD0E8, on = 0x1BC5BD, off = 0x2B3848, track = 0x2A3747,
    txt = 0xE6EDF3, lab = 0xB4C0CE, mut = 0x7F90A4, white = 0xFFFFFF, badge = 0x17303D,
    grn = 0x10B981, grnh = 0x0EA371, grna = 0x0C8F63,
    red = 0xEF4444, redh = 0xDC3A3A, reda = 0xC53030,
    redbg = 0x2A1B22, redbgh = 0x3A2029, redbga = 0x47262F, redbd = 0x5A2A33, redtx = 0xF87171,
}
function UI.hex(h, a)
    return imgui.ImVec4(math.floor(h / 65536) % 256 / 255, math.floor(h / 256) % 256 / 255, h % 256 / 255, a or 1)
end
function UI.u32(h, a)
    local al = a or 1
    local row = UI.u32c[al]
    if not row then row = {}; UI.u32c[al] = row end
    local c = row[h]
    if c then return c end
    c = UI.u32raw(h, a); row[h] = c
    return c
end
function UI.u32raw(h, a)
    local r, g, b = math.floor(h / 65536) % 256, math.floor(h / 256) % 256, h % 256
    return math.floor((a or 1) * 255 + 0.5) * 16777216 + b * 65536 + g * 256 + r
end
function UI.mix(h1, h2, t)
    local function ch(sh)
        local a, b = math.floor(h1 / sh) % 256, math.floor(h2 / sh) % 256
        return math.floor(a + (b - a) * t + 0.5)
    end
    return 4278190080 + ch(1) * 65536 + ch(256) * 256 + ch(65536)
end
for k, h in pairs(UI.p) do UI.v[k] = UI.hex(h); UI.u[k] = UI.u32(h) end
UI.v.clear = imgui.ImVec4(0, 0, 0, 0)
UI.v.sel = UI.hex(0x229ED9, 0.35)

-- ----- цветовая схема: акцентный цвет + пересчёт палитры -----
UI.base = {}                                     -- исходная палитра («По умолчанию»)
for k, h in pairs(UI.p) do UI.base[k] = h end
UI.skin = {
    col = imgui.new.float[3](), col2 = imgui.new.float[3](), auto2 = 0x4FD0E8,
    list = {
        { 'По умолчанию', 0x229ED9 }, { 'Красный', 0xE5484D }, { 'Фиолетовый', 0x8B5CF6 },
        { 'Зелёный', 0x22C55E }, { 'Синий', 0x3B82F6 }, { 'Оранжевый', 0xF97316 },
    },
}
function UI.mixh(h1, h2, t)                      -- смешение двух 0xRRGGBB
    local function ch(sh)
        local a, b = math.floor(h1 / sh) % 256, math.floor(h2 / sh) % 256
        return math.floor(a + (b - a) * t + 0.5)
    end
    return ch(65536) * 65536 + ch(256) * 256 + ch(1)
end
function UI.fill(col, x)                         -- 0xRRGGBB -> float[3]
    col[0], col[1], col[2] = math.floor(x / 65536) % 256 / 255, math.floor(x / 256) % 256 / 255, x % 256 / 255
end
function UI.packRgb(c)                           -- float[3] -> 0xRRGGBB
    return math.floor(c[0] * 255 + 0.5) * 65536 + math.floor(c[1] * 255 + 0.5) * 256 + math.floor(c[2] * 255 + 0.5)
end
-- ColorPicker3 прямо в меню: без боковой панели Current/Original, без превью и полей ввода
UI.skin.flags = 0
for _, n in ipairs({ 'NoSidePreview', 'NoSmallPreview', 'NoInputs' }) do UI.skin.flags = UI.skin.flags + (imgui.ColorEditFlags[n] or 0) end

-- акцентный цвет: только кнопки, активные элементы, иконки, переключатели и подсветка (фон остаётся исходным)
function UI.skinApply()
    UI.u32c = {}                                 -- кэш u32-цветов пересоздаётся только при смене темы
    local P, B, mx, hex = UI.p, UI.base, UI.mixh, R.skin.hex
    for k, h in pairs(B) do P[k] = h end
    if hex ~= B.acc then
        local lum = (math.floor(hex / 65536) % 256 * 0.299 + math.floor(hex / 256) % 256 * 0.587 + hex % 256 * 0.114) / 255
        local a = lum < 0.35 and mx(hex, 0xFFFFFF, (0.35 - lum) / (1 - lum)) or hex   -- слишком тёмный цвет подсветляем
        P.acc, P.cyan, P.cyanh, P.on = a, mx(a, 0xFFFFFF, 0.12), mx(a, 0xFFFFFF, 0.40), mx(a, 0xFFFFFF, 0.05)
        P.accbg, P.accbgh, P.accbga, P.accbd = mx(P.win, a, 0.20), mx(P.win, a, 0.28), mx(P.win, a, 0.38), mx(P.win, a, 0.62)
        P.rowhl, P.rowhi, P.badge = mx(P.row, a, 0.12), mx(P.row, a, 0.10), mx(P.bar, a, 0.18)
        P.hdrh, P.hdra = mx(P.hdr, a, 0.10), mx(P.hdr, a, 0.22)
    end
    UI.skin.auto2 = P.cyanh                      -- второй акцент по умолчанию
    local h2 = R.skin.hex2
    if h2 then                                   -- второй акцент: наведение, нажатие, подсветка текста
        P.cyanh = h2
        P.accbgh, P.accbga = mx(P.win, h2, 0.28), mx(P.win, h2, 0.38)
        P.rowhi, P.hdrh, P.hdra = mx(P.row, h2, 0.10), mx(P.hdr, h2, 0.10), mx(P.hdr, h2, 0.22)
    end
    for k, h in pairs(P) do UI.v[k] = UI.hex(h); UI.u[k] = UI.u32(h) end
    UI.v.sel = UI.hex(P.acc, 0.35)
    R.skinDirty = false
end

UI.theme = {
    { 'WindowBg', 'win' }, { 'ChildBg', 'card' }, { 'PopupBg', 'card' }, { 'Border', 'bd' }, { 'Separator', 'bd' },
    { 'Text', 'txt' }, { 'TextDisabled', 'mut' }, { 'TextSelectedBg', 'sel' },
    { 'FrameBg', 'row' }, { 'FrameBgHovered', 'rowhi' }, { 'FrameBgActive', 'rowhi' },
    { 'Button', 'row' }, { 'ButtonHovered', 'rowhi' }, { 'ButtonActive', 'hdra' },
    { 'Header', 'hdr' }, { 'HeaderHovered', 'hdrh' }, { 'HeaderActive', 'hdra' },
    { 'SliderGrab', 'cyan' }, { 'SliderGrabActive', 'cyanh' }, { 'CheckMark', 'cyan' },
    { 'ScrollbarBg', 'clear' }, { 'ScrollbarGrab', 'off' }, { 'ScrollbarGrabHovered', 'rowhi' }, { 'ScrollbarGrabActive', 'hdra' },
    { 'PlotHistogram', 'cyan' }, { 'ResizeGrip', 'clear' }, { 'ResizeGripHovered', 'clear' }, { 'ResizeGripActive', 'clear' },
}
UI.vars = {
    { 'WindowRounding', 12 }, { 'WindowBorderSize', 1 }, { 'ChildRounding', 10 }, { 'ChildBorderSize', 1 },
    { 'FrameRounding', 8 }, { 'FrameBorderSize', 0 }, { 'GrabRounding', 8 }, { 'GrabMinSize', 16 },
    { 'PopupRounding', 8 }, { 'ScrollbarSize', 7 }, { 'ScrollbarRounding', 4 },
    { 'ItemSpacing', { 8, 7 } }, { 'FramePadding', { 10, 7 } }, { 'WindowPadding', { 0, 0 } },
}
UI.kinds = {
    ghost  = { 'row', 'rowhi', 'hdra', 'txt', 'bd2' },
    green  = { 'grn', 'grnh', 'grna', 'white', 'clear' },
    red    = { 'red', 'redh', 'reda', 'white', 'clear' },
    danger = { 'redbg', 'redbgh', 'redbga', 'redtx', 'redbd' },
    accent = { 'accbg', 'accbgh', 'accbga', 'cyanh', 'accbd' },
}
UI.tabs = {
    { 'home', 'Главное', u8'Главное' }, { 'farm', 'Ферма', u8'Ферма' }, { 'mine', 'Шахта', u8'Шахта' },
    { 'shard', 'Фарм осколки', u8'Фарм осколки' }, { 'gear', 'Настройки', u8'Настройки' },
}
UI.keys = { 'h', 'f', 'm', 's', 'g' }
UI.ct = {
    h = { 'palette', 'ЦВЕТА', 'СОСТОЯНИЕ' },
    f = { 'farm', 'НАСТРОЙКИ ФЕРМЫ', 'СТАТИСТИКА' },
    m = { 'mine', 'НАСТРОЙКИ ШАХТЫ', 'СТАТИСТИКА' },
    s = { 'shard', 'НАСТРОЙКИ ФАРМА ОСКОЛКОВ', 'СОСТОЯНИЕ' },
    g = { 'gear', 'ОБЩИЕ НАСТРОЙКИ', 'КОНФИГИ НАСТРОЕК', 'cfg' },
}
UI.res = {
    flax = { 0xC3A6FF, 'c' }, cotton = { 0x9FD3F5, 'c' }, coal = { 0x6B7787, 'c' }, rare = { 0x7FA6E8, 'd' },
    stone = { 0x8B97A5, 'c' }, metal = { 0x9AA9B8, 'd' }, bronze = { 0xCD7F32, 'c' }, silver = { 0xD0D8E0, 'c' },
    gold = { 0xF2C94C, 'c' }, info = { 0x9AA9B8, 'i' }, eye = { 0x9AA9B8, 'i' },
}

function UI.push()
    local n = 0
    for _, t in ipairs(UI.theme) do
        local c = imgui.Col[t[1]]
        if c then imgui.PushStyleColor(c, UI.v[t[2]]); n = n + 1 end
    end
    UI.pc = n
    if not UI.varC then                              -- один раз: разрешённые StyleVar и готовые ImVec2
        UI.varC = {}
        for _, t in ipairs(UI.vars) do
            local sv = imgui.StyleVar[t[1]]
            if sv then UI.varC[#UI.varC + 1] = { sv, type(t[2]) == 'table' and imgui.ImVec2(t[2][1], t[2][2]) or nil, t[2] } end
        end
    end
    local vc = UI.varC
    for i = 1, #vc do
        local e = vc[i]
        if e[2] then imgui.PushStyleVarVec2(e[1], e[2]) else imgui.PushStyleVarFloat(e[1], e[3]) end
    end
    UI.vc = #vc
end
function UI.pop()
    imgui.PopStyleVar(UI.vc)
    imgui.PopStyleColor(UI.pc)
end

-- ----- иконки (рисуются через ImDrawList, без текстур) -----
function UI.icon(kind, x, y, col)
    local dl, V = imgui.GetWindowDrawList(), imgui.ImVec2
    if kind == 'farm' then
        dl:AddLine(V(x, y + 7), V(x, y - 1), col, 2)
        dl:AddCircleFilled(V(x - 4, y - 3), 4, col, 12)
        dl:AddCircleFilled(V(x + 4, y - 5), 4, col, 12)
    elseif kind == 'mine' then
        dl:AddLine(V(x - 6, y + 7), V(x + 3, y - 4), col, 2)
        dl:AddLine(V(x - 7, y - 3), V(x - 1, y - 8), col, 2)
        dl:AddLine(V(x - 1, y - 8), V(x + 7, y - 1), col, 2)
    elseif kind == 'shard' then
        dl:AddQuadFilled(V(x, y - 8), V(x + 6, y - 1), V(x, y + 8), V(x - 6, y - 1), col)
    elseif kind == 'gear' then
        for i = 0, 7 do
            local a = i * math.pi / 4
            dl:AddLine(V(x + math.cos(a) * 5.5, y + math.sin(a) * 5.5), V(x + math.cos(a) * 8, y + math.sin(a) * 8), col, 3)
        end
        dl:AddCircle(V(x, y), 5, col, 14, 2)
    elseif kind == 'home' then
        dl:AddLine(V(x - 8, y - 1), V(x, y - 8), col, 2)
        dl:AddLine(V(x, y - 8), V(x + 8, y - 1), col, 2)
        dl:AddRectFilled(V(x - 5, y - 1), V(x + 5, y + 7), col, 1)
    elseif kind == 'palette' then
        dl:AddCircle(V(x, y), 8, col, 18, 1.8)
        dl:AddCircleFilled(V(x - 3.5, y - 2.5), 1.6, col, 8)
        dl:AddCircleFilled(V(x + 0.5, y - 4.5), 1.6, col, 8)
        dl:AddCircleFilled(V(x + 4, y - 1.5), 1.6, col, 8)
        dl:AddCircleFilled(V(x - 2.5, y + 3), 1.6, col, 8)
    elseif kind == 'cfg' then
        dl:AddRect(V(x - 5, y - 7), V(x + 5, y + 7), col, 2)
        dl:AddLine(V(x - 2.5, y - 3), V(x + 2.5, y - 3), col, 1.6)
        dl:AddLine(V(x - 2.5, y), V(x + 2.5, y), col, 1.6)
        dl:AddLine(V(x - 2.5, y + 3), V(x + 1, y + 3), col, 1.6)
    elseif kind == 'chart' then
        dl:AddRectFilled(V(x - 6, y + 1), V(x - 3, y + 6), col, 1)
        dl:AddRectFilled(V(x - 1.5, y - 3), V(x + 1.5, y + 6), col, 1)
        dl:AddRectFilled(V(x + 3, y - 7), V(x + 6, y + 6), col, 1)
    end
end
function UI.dot(kind, x, y)
    local dl, V = imgui.GetWindowDrawList(), imgui.ImVec2
    local r = UI.res[kind] or UI.res.info
    local col = UI.u32(r[1])
    if r[2] == 'c' then
        dl:AddCircleFilled(V(x, y), 7, col, 16)
        dl:AddCircleFilled(V(x - 2, y - 2), 2.2, UI.u32(0xFFFFFF, 0.35), 8)
    elseif r[2] == 'd' then
        dl:AddQuadFilled(V(x, y - 8), V(x + 7, y), V(x, y + 8), V(x - 7, y), col)
        dl:AddQuadFilled(V(x, y - 8), V(x + 7, y), V(x, y), V(x - 7, y), UI.u32(0xFFFFFF, 0.25))
    else
        dl:AddCircle(V(x, y), 7, col, 16, 1.5)
        dl:AddCircleFilled(V(x, y - 3), 1.1, col, 6)
        dl:AddLine(V(x, y - 0.5), V(x, y + 3.5), col, 1.6)
    end
end

-- ----- виджеты -----
function UI.toggle(l, s, k)
    local V, u = imgui.ImVec2, UI.u
    local buf, id = C[s][k], '##tg' .. s .. k
    local lbl = u8((l:gsub('##.*$', '')))
    local avail = imgui.GetContentRegionAvail().x
    local region = avail - 54
    local ts = imgui.CalcTextSize(lbl, nil, false, region)
    local rh = math.max(30, ts.y + 12)
    local p = imgui.GetCursorScreenPos()
    if imgui.InvisibleButton(id, V(avail, rh)) then buf[0] = not buf[0]; R.dirty = true end
    local hov = imgui.IsItemHovered()
    local after = imgui.GetCursorScreenPos()
    local target = buf[0] and 1 or 0
    local a = UI.anim[id] or target
    a = a + (target - a) * math.min(1, imgui.GetIO().DeltaTime * 14)
    UI.anim[id] = a
    local dl = imgui.GetWindowDrawList()
    local tx, ty = p.x + avail - 40, p.y + (rh - 22) / 2
    dl:AddRectFilled(V(tx, ty), V(tx + 40, ty + 22), UI.mix(UI.p.off, UI.p.on, a), 11)
    dl:AddCircleFilled(V(tx + 11 + a * 18, ty + 11), 8, u.white, 16)
    imgui.SetCursorScreenPos(V(p.x, p.y + (rh - ts.y) / 2))
    imgui.PushStyleColor(imgui.Col.Text, hov and UI.v.txt or UI.v.lab)
    imgui.PushTextWrapPos(imgui.GetCursorPos().x + region)
    imgui.TextUnformatted(lbl)
    imgui.PopTextWrapPos()
    imgui.PopStyleColor()
    imgui.SetCursorScreenPos(after)
end

function UI.slider(l, s, k, a, b, fmt, isInt)
    local V, u = imgui.ImVec2, UI.u
    local buf = C[s][k]
    local lbl = u8((l:gsub('##.*$', '')))
    local avail = imgui.GetContentRegionAvail().x
    local sw = math.max(60, avail - 50)
    local dl = imgui.GetWindowDrawList()
    local p = imgui.GetCursorScreenPos()
    imgui.PushStyleVarVec2(imgui.StyleVar.FramePadding, UI.vec(2, 3))
    local fh = imgui.GetFrameHeight()
    local inner = sw - 4
    local gs = 16
    if isInt and b > a then gs = math.max(inner / (b - a + 1), 16) end
    gs = math.min(gs, inner)
    local frac = (b > a) and math.min(1, math.max(0, (buf[0] - a) / (b - a))) or 0
    local cy = p.y + fh / 2
    local gx = p.x + 2 + gs / 2 + (inner - gs) * frac
    dl:AddRectFilled(V(p.x + 2, cy - 2.5), V(p.x + sw - 2, cy + 2.5), u.track, 3)
    dl:AddRectFilled(V(p.x + 2, cy - 2.5), V(gx, cy + 2.5), u.cyan, 3)
    imgui.SetNextItemWidth(sw)
    imgui.PushStyleColor(imgui.Col.FrameBg, UI.v.clear)
    imgui.PushStyleColor(imgui.Col.FrameBgHovered, UI.v.clear)
    imgui.PushStyleColor(imgui.Col.FrameBgActive, UI.v.clear)
    imgui.PushStyleColor(imgui.Col.Text, UI.v.clear)
    local ch
    if isInt then ch = imgui.SliderInt('##sl' .. s .. k, buf, a, b, fmt)
    else ch = imgui.SliderFloat('##sl' .. s .. k, buf, a, b, fmt) end
    imgui.PopStyleColor(4)
    imgui.PopStyleVar()
    if ch then R.dirty = true end
    local vs = fmt:format(buf[0])
    dl:AddText(V(p.x + sw + 10, p.y + (fh - imgui.GetTextLineHeight()) / 2), u.txt, vs)
    imgui.PushStyleColor(imgui.Col.Text, UI.v.mut)
    imgui.PushTextWrapPos(0)
    imgui.TextUnformatted(lbl)
    imgui.PopTextWrapPos()
    imgui.PopStyleColor()
    imgui.Dummy(UI.vec(0, 3))
    return ch
end

function UI.btn(l, kind, w, h)
    UI.sep()
    local K, v = UI.kinds[kind or 'ghost'], UI.v
    imgui.PushStyleColor(imgui.Col.Button, v[K[1]])
    imgui.PushStyleColor(imgui.Col.ButtonHovered, v[K[2]])
    imgui.PushStyleColor(imgui.Col.ButtonActive, v[K[3]])
    imgui.PushStyleColor(imgui.Col.Text, v[K[4]])
    imgui.PushStyleColor(imgui.Col.Border, v[K[5]])
    imgui.PushStyleVarFloat(imgui.StyleVar.FrameBorderSize, K[5] ~= 'clear' and 1 or 0)
    local c = imgui.Button(u8(l), UI.vec(w or -1, h or 32))
    imgui.PopStyleVar()
    imgui.PopStyleColor(5)
    return c
end

function UI.pair(a, b, ka, kb)
    UI.sep()
    local on = UI.sepOn
    UI.sepOn = false                                -- разделитель только над парой, не между её кнопками
    local w = (imgui.GetContentRegionAvail().x - imgui.GetStyle().ItemSpacing.x) / 2
    local c1 = UI.btn(a, ka, w)
    imgui.SameLine()
    local c2 = UI.btn(b, kb, w)
    UI.sepOn = on
    return c1, c2
end

-- кнопка-пресет цвета: точка цвета + название, выбранный выделяется как активная вкладка
function UI.swatch(id, l, hex, sel, w, h)
    local V, u = imgui.ImVec2, UI.u
    local p = imgui.GetCursorScreenPos()
    local clicked = imgui.InvisibleButton(id, V(w, h))
    local hov = imgui.IsItemHovered()
    local dl = imgui.GetWindowDrawList()
    local b, cy = V(p.x + w, p.y + h), p.y + h / 2
    dl:AddRectFilled(p, b, sel and u.accbg or (hov and u.rowhi or u.row), 8)
    dl:AddRect(p, b, sel and u.accbd or u.bd2, 8)
    dl:AddCircleFilled(V(p.x + 18, cy), 7, UI.u32(hex), 16)
    dl:AddCircleFilled(V(p.x + 16, cy - 2), 2.2, UI.u32(0xFFFFFF, 0.35), 8)
    dl:AddText(V(p.x + 34, cy - imgui.GetTextLineHeight() / 2), (sel or hov) and u.txt or u.lab, u8(l))
    return clicked
end

function UI.go(on, suffix)
    local V = imgui.ImVec2
    local word = on and 'СТОП' or 'СТАРТ'
    local clicked = UI.btn(word .. (suffix or ''), on and 'red' or 'green', -1, 42)
    local a, b = imgui.GetItemRectMin(), imgui.GetItemRectMax()
    local dl, white = imgui.GetWindowDrawList(), UI.u.white
    local cx, cy = (a.x + b.x) / 2, (a.y + b.y) / 2
    local ix = cx - imgui.CalcTextSize(u8(word)).x / 2 - 16
    if on then
        dl:AddRectFilled(V(ix - 5, cy - 5), V(ix + 5, cy + 5), white, 2)
    else
        dl:AddTriangleFilled(V(ix - 4, cy - 6), V(ix - 4, cy + 6), V(ix + 7, cy), white)
    end
    return clicked
end

function UI.hdr(l, sub, flags)
    UI.sepNeed = false
    imgui.Dummy(UI.vec(0, 1))
    imgui.PushStyleVarVec2(imgui.StyleVar.FramePadding, UI.vec(12, 9))
    imgui.PushStyleVarFloat(imgui.StyleVar.FrameBorderSize, 1)
    local o
    if flags then o = imgui.CollapsingHeader(u8(l), flags) else o = imgui.CollapsingHeader(u8(l)) end
    imgui.PopStyleVar(2)
    if sub then UI.note(sub) end
    return o
end

function UI.note(t)
    imgui.PushStyleColor(imgui.Col.Text, UI.v.mut)
    imgui.TextWrapped(u8(t))
    imgui.PopStyleColor()
end

-- тонкий разделитель между настройками (только вкладки «Ферма», «Шахта», «Фарм осколки»: UI.sepOn включается в UI.frame)
UI.sepOn, UI.sepNeed = false, false
function UI.sep()
    if not UI.sepOn then return end
    if UI.sepNeed then
        local V = imgui.ImVec2
        local p, w = imgui.GetCursorScreenPos(), imgui.GetContentRegionAvail().x
        imgui.GetWindowDrawList():AddLine(V(p.x, p.y), V(p.x + w, p.y), UI.u.bd, 1)
        imgui.Dummy(V(w, 1))
    end
    UI.sepNeed = true
end

function UI.cardTitle(ico, txt)
    UI.sepNeed = false
    local p = imgui.GetCursorScreenPos()
    UI.icon(ico, p.x + 8, p.y + 9, UI.u.mut)
    imgui.GetWindowDrawList():AddText(imgui.ImVec2(p.x + 24, p.y + 1), UI.u.mut, u8(txt))
    imgui.Dummy(UI.vec(1, 22))
end

function UI.stat(lbl, val, sub, vc, ico, hi)
    local V, u = imgui.ImVec2, UI.u
    local dl = imgui.GetWindowDrawList()
    local p = imgui.GetCursorScreenPos()
    local w, h = imgui.GetContentRegionAvail().x, 34
    imgui.Dummy(V(w, h))
    dl:AddRectFilled(p, V(p.x + w, p.y + h), hi and u.rowhl or u.row, 8)
    if hi then dl:AddRect(p, V(p.x + w, p.y + h), u.accbd, 8) end
    local ty = p.y + (h - imgui.GetTextLineHeight()) / 2
    UI.dot(ico, p.x + 18, p.y + h / 2)
    local lt = u8(lbl)
    dl:AddText(V(p.x + 34, ty), u.lab, lt)
    local right = p.x + w - 12
    val = tostring(val)
    local limit = w - 46 - imgui.CalcTextSize(lt).x - 12
    if limit > 30 and imgui.CalcTextSize(u8(val)).x > limit then
        while #val > 1 and imgui.CalcTextSize(u8(val .. '...')).x > limit do val = val:sub(1, -2) end
        val = val .. '...'
    end
    if sub then
        local st = u8(sub)
        local sw = imgui.CalcTextSize(st).x
        dl:AddText(V(right - sw, ty), u.mut, st)
        right = right - sw - 6
    end
    local vt = u8(val)
    dl:AddText(V(right - imgui.CalcTextSize(vt).x, ty), vc and u[vc] or u.txt, vt)
end

local function CB(l, s, k) UI.sep(); UI.toggle(l, s, k) end
local function SI(l, s, k, a, b) UI.sep(); UI.slider(l, s, k, a, b, '%d', true) end
local function SF(l, s, k, a, b, f) UI.sep(); UI.slider(l, s, k, a, b, f or '%.1f', false) end

local function startBtn(b)
    local on = R.act == b
    if UI.go(on) then
        if on then R.act = nil; R.off = '' else if S.run then S.stop('включён другой бот') end; R.act = b end
    end
end

local function uiFarm()
    CB('Лён', 'f', 'flax')
    CB('Хлопок', 'f', 'cotton')
    SF('Дистанция до грядки', 'f', 'pick', 1.0, 3.0)
    SF('Радиус обнаружения игрока у грядки, м', 'f', 'occR', 1.0, 10.0)
    if UI.hdr('Мини-игра') then
        SI('Интервал кликов, мс', 'f', 'clickInt', 30, 200)
        SI('Разброс интервала, мс', 'f', 'clickJit', 0, 100)
        SI('Макс. время мини-игры, мс', 'f', 'gameTime', 3000, 20000)
        CB('Идти к другой грядке, если мини-игра не началась', 'f', 'startChk')
        SF('Ждать начала мини-игры, с', 'f', 'startSec', 1.0, 15.0)
    end
    if UI.hdr('Призыв миньонов', '(если есть скин-наследник дома)') then
        CB('Активный скин', 'f', 'skin')
        UI.sep()
        if imgui.InputInt(u8'Перезарядка, с', C.f.mnCd) then
            if C.f.mnCd[0] < 10 then C.f.mnCd[0] = 10 end
            R.dirty = true
        end
        SI('Ожидание открытия меню (U), мс', 'f', 'mnOpen', 200, 3000)
        CB('Закрывать меню (Esc) после клика', 'f', 'mnEsc')
        UI.sep()
        if imgui.InputInt(u8'Кнопка "Позвать двойников": X', C.f.mnX) then R.dirty = true end
        UI.sep()
        if imgui.InputInt(u8'Кнопка "Позвать двойников": Y', C.f.mnY) then R.dirty = true end
        if UI.btn(R.mnBinding and 'Наведите курсор и нажмите Ctrl...' or 'Захватить позицию кнопки') and not R.mnBinding then
            lua_thread.create(captureMinionPos)
        end
        if C.f.skin[0] then
            UI.sep(); UI.sepNeed = false            -- строка статуса - подпись к кнопкам ниже
            if R.minionAt < 0 then
                imgui.Text(u8'Первый призыв - сразу при работе бота')
            else
                local rem = math.max(0, C.f.mnCd[0] - (os.clock() - R.minionAt))
                imgui.Text(u8(('Следующий призыв через: %d:%02d'):format(math.floor(rem / 60), math.floor(rem % 60))))
            end
        end
        local c1, c2 = UI.pair('Призвать сейчас', 'Сбросить таймер')
        if c1 then
            C.win[0] = false
            if R.act == 'f' then R.minionReq = true
            else lua_thread.create(function() wait(300); summonMinions() end) end
        end
        if c2 then R.minionAt = os.clock() end
        UI.note('X/Y - пиксели от левого верхнего угла окна игры. Окно /rfbot закроется на время клика.')
    end
end

local function uiMine()
    CB('Режим прогуливания (когда жил нет)', 'm', 'wander')
    SF('Дистанция до жилы', 'm', 'pick', 0.8, 3.0)
    if UI.hdr('Добыча и движение') then
        SF('Задержка перед походом к жиле, с', 'm', 'seeDelay', 0.0, 3.0)
        CB('Нажимать Alt для старта мини-игры', 'm', 'useAlt')
        SI('Интервал кликов, мс', 'm', 'clickInt', 30, 1000)
        SI('Разброс интервала, мс', 'm', 'clickJit', 0, 100)
        SI('Макс. время мини-игры, мс', 'm', 'gameTime', 3000, 20000)
        CB('Идти к другой жиле, если мини-игра не началась', 'm', 'startChk')
        SF('Ждать начала мини-игры, с', 'm', 'startSec', 2.0, 15.0)
        SI('Повторов расколотой жилы', 'm', 'maxRepeat', 0, 6)
        SF('Радиус прогулки без жил, м', 'm', 'wanderR', 4.0, 30.0, '%.0f')
        SI('Ожидание мин, с', 'm', 'waitMin', 0, 20)
        SI('Ожидание макс, с', 'm', 'waitMax', 1, 30)
        SF('Радиус "жила занята игроком", м', 'm', 'occR', 0.8, 3.0)
        CB('Обход препятствий', 'm', 'avoid')
        CB('Прыжки', 'm', 'jump')
    end
    if UI.hdr('Зоны-препятствия и ЧС жил') then
        SF('Радиус зоны-препятствия, м', 'm', 'zoneR', 0.5, 15.0)
        UI.sep(); UI.sepNeed = false                -- строка со счётчиками - подпись к кнопкам ниже
        imgui.Text(u8(('Зон: %d   ЧС-точек: %d'):format(#M.zones, #M.chs)))
        local c1, c2 = UI.pair('Добавить зону##rbzn', 'Очистить зоны##rbzn')
        if c1 then
            local x, y, z = getCharCoordinates(PLAYER_PED)
            M.zones[#M.zones + 1] = { x, y, z }; saveCfg()
        end
        if c2 then M.zones = {}; saveCfg() end
        local c3, c4 = UI.pair('Добавить в ЧС жил##rbch', 'Очистить ЧС жил##rbch')
        if c3 then
            local x, y, z = getCharCoordinates(PLAYER_PED)
            M.chs[#M.chs + 1] = { x, y, z }; saveCfg()
        end
        if c4 then M.chs = {}; saveCfg() end
    end
end

local function uiMain()
    if UI.hdr('Цвет интерфейса', nil, imgui.TreeNodeFlags.DefaultOpen) then
        local sk, S = R.skin, UI.skin
        UI.note('Пресеты акцентного цвета')
        local w = (imgui.GetContentRegionAvail().x - imgui.GetStyle().ItemSpacing.x) / 2
        for i, pr in ipairs(S.list) do
            if UI.swatch('##rbsw' .. i, pr[1], pr[2], sk.preset == i, w, 32) then
                sk.preset, sk.hex, sk.hex2, R.skinDirty, R.dirty = i, pr[2], nil, true, true
            end
            if i % 2 == 1 then imgui.SameLine() end
        end
        -- два пикера в две колонки (по половине ширины) с вертикальным разделителем
        local V, dl = imgui.ImVec2, imgui.GetWindowDrawList()
        local gap = 13
        local w = math.floor((imgui.GetContentRegionAvail().x - gap) / 2)
        local x0, p0 = imgui.GetCursorPosX(), imgui.GetCursorScreenPos()
        local h2 = sk.hex2 or S.auto2
        if UI.packRgb(S.col) ~= sk.hex then UI.fill(S.col, sk.hex) end
        if UI.packRgb(S.col2) ~= h2 then UI.fill(S.col2, h2) end
        local labels = { 'Основной акцент: кнопки, иконки, переключатели', 'Второй акцент: наведение, нажатие, подсветка текста' }
        for i = 1, 2 do                              -- строка подписей
            if i == 2 then imgui.SameLine(x0 + w + gap) end
            imgui.BeginGroup()
            imgui.PushStyleColor(imgui.Col.Text, UI.v.mut)
            imgui.PushTextWrapPos(imgui.GetCursorPosX() + w)
            imgui.TextWrapped(u8(labels[i]))
            imgui.PopTextWrapPos()
            imgui.PopStyleColor()
            imgui.EndGroup()
        end
        for i = 1, 2 do                              -- строка пикеров
            if i == 2 then imgui.SameLine(x0 + w + gap) end
            imgui.BeginGroup()
            imgui.SetNextItemWidth(w)
            if i == 1 then
                if imgui.ColorPicker3('##rbcol1', S.col, S.flags) then
                    sk.preset, sk.hex, R.skinDirty, R.dirty = 0, UI.packRgb(S.col), true, true
                end
            elseif imgui.ColorPicker3('##rbcol2', S.col2, S.flags) then
                sk.hex2, R.skinDirty, R.dirty = UI.packRgb(S.col2), true, true
            end
            imgui.EndGroup()
        end
        local ey = imgui.GetCursorScreenPos().y - imgui.GetStyle().ItemSpacing.y
        dl:AddLine(V(p0.x + w + gap / 2, p0.y), V(p0.x + w + gap / 2, ey), UI.u.bd2)
        imgui.Dummy(UI.vec(0, 2))
        local c1, c2 = UI.pair('Сохранить цвет', 'Второй авто', 'accent')
        if c1 then
            saveCfg()
            if CM.th.cur then CM.th:save(CM.th.cur) end
            R.skinNote = os.clock() + 3
        end
        if c2 then sk.hex2, R.skinDirty, R.dirty = nil, true, true end
        if os.clock() < R.skinNote then
            imgui.PushStyleColor(imgui.Col.Text, UI.v.grn)
            imgui.TextWrapped(u8'Цвет сохранён')
            imgui.PopStyleColor()
        end
    end
end

local function uiSettings()
    UI.v.warnred = UI.v.warnred or imgui.ImVec4(1, 0.3, 0.3, 1)
    local red = UI.v.warnred
    if UI.hdr('Движение и задержки', nil, imgui.TreeNodeFlags.DefaultOpen) then
        CB('Бег (зажать Shift)', 'g', 'run')
        SF('Плавность поворота', 'g', 'rot', 0.04, 1.00, '%.2f')
        SI('Ожидание после Alt, мс', 'g', 'startWait', 50, 2000)
        SI('Пауза после добычи/удара, мс', 'g', 'delayHit', 0, 2000)
    end
    if UI.hdr('Anti-Admin') then
        CB('Anti-Admin', 'g', 'anti')
        CB('Пауза бота при сообщении админа', 'g', 'pause')
        CB('Только сообщения с моим ником', 'g', 'onlyMe')
        imgui.InputText(u8'Префикс ответа ({id})', C.pref, ffi.sizeof(C.pref))
    end
    if UI.hdr('Авто-еда') then
        CB('Авто-еда (команда /eat)', 'g', 'eat')
        SI('Есть, когда еда ниже (0-100)', 'g', 'eatBelow', 5, 90)
        CB('Инвертировать (в игре 100 = голоден)', 'g', 'invHunger')
        CB('Выключать бота, если закончатся чипсы', 'g', 'stopChips')
        SI('Если еда не определяется: раз в N мин', 'g', 'eatEvery', 1, 60)
        imgui.TextWrapped(R.hunger and u8('Значение еды из игры: ' .. R.hunger) or u8'Значение еды не определено (работает таймер)')
        if UI.btn('Съесть чипсы сейчас') then R.eatReq = true end
    end
    if UI.hdr('Чай и горячие клавиши') then
        CB('Использовать чай автоматически', 'g', 'tea')
        SI('Интервал, мин', 'g', 'teaMin', 10, 360)
        imgui.Text(u8('Клавиша чая: ' .. (R.teaKey ~= 0 and keyName(R.teaKey) or 'не назначена')))
        imgui.SameLine()
        if UI.btn(R.binding and 'Нажмите клавишу...' or 'Назначить', 'ghost', -1, 28) and not R.binding then
            lua_thread.create(captureKey)
        end
        if C.g.tea[0] and R.teaAt > 0 then
            local rem = math.max(0, C.g.teaMin[0] * 60 - (os.time() - R.teaAt))
            imgui.Text(u8(('Следующий чай через: %d:%02d'):format(math.floor(rem / 3600), math.floor(rem % 3600 / 60))))
        end
        local c1, c2 = UI.pair('Использовать сейчас', 'Сбросить таймер')
        if c1 then requestTea() end
        if c2 then R.teaAt = os.time(); R.dirty = true end
    end
    if UI.hdr('Telegram') then
        if not HAVE_TG then imgui.TextColored(red, u8(okE and 'Нет библиотеки requests!' or 'Нет библиотеки effil!')) end
        CB('Telegram включён', 'g', 'tg')
        imgui.InputText(u8'Токен бота', C.tok, ffi.sizeof(C.tok), imgui.InputTextFlags.Password)
        imgui.InputText(u8'Chat ID', C.chat, ffi.sizeof(C.chat))
        local tp = ffi.string(C.tok):match('^(%d+):')
        if tp and tp == ffi.string(C.chat) then
            imgui.TextColored(red, u8'Это ID бота! Нужен ВАШ Chat ID (напишите боту /start)')
        end
        if UI.btn('Тест в Telegram', 'accent') then
            saveCfg()
            local x, k = screen('main')
            tgSend(x, k)
        end
        if R.tgErr ~= '' then imgui.TextWrapped(u8('Ошибка TG: ' .. esc(R.tgErr))) end
    end
end

local function uiShard()
    local function pt(name, key, id)
        if UI.btn('Поставить точку ' .. name .. '##' .. id) then
            local x, y, z = getCharCoordinates(PLAYER_PED)
            S[key] = { x, y, z }; saveCfg(); msg('Фарм: точка ' .. name .. ' установлена')
        end
        local p = S[key]
        imgui.Text(p and ('%s: %.1f  %.1f  %.1f'):format(name, p[1], p[2], p[3]) or u8(name .. ': не задана'))
    end
    pt('A', 'A', 'sha')
    UI.sep(); UI.sepNeed = false                    -- линия до смещения курсора; кнопка ниже сама разделитель не рисует
    local bw = 180
    imgui.SetCursorPosX(imgui.GetCursorPosX() + math.max(0, (imgui.GetContentRegionAvail().x - bw) / 2))
    if UI.btn('Сбросить метки##shrst', 'ghost', bw, 32) then
        if S.run then S.stop() end
        S.A, S.B = nil, nil; saveCfg(); msg('Фарм: метки A и B сброшены')
    end
    pt('B', 'B', 'shb')
    SF('Радиус точки, м##sh1', 'g', 'shRadius', 2.0, 30.0)
    SI('Пауза у точки, мс##sh2', 'g', 'shDelay', 0, 2000)
    CB('Руление (A/D) по линии##sh3', 'g', 'shSteer')
    if C.g.shSteer[0] then
        SF('Мёртвая зона##sh4', 'g', 'shDead', 2.0, 25.0, '%.0f')
        SF('Заглядывание, м##sh5', 'g', 'shLook', 1.0, 10.0)
    end
    CB('Авто-нитро (только разгон)##sh6', 'g', 'shNitro')
    if C.g.shNitro[0] then
        UI.sep()
        if imgui.RadioButtonIntPtr(u8'Alt##shk0', C.g.shNitroKey, 0) then R.dirty = true end
        imgui.SameLine()
        if imgui.RadioButtonIntPtr(u8'ЛКМ##shk1', C.g.shNitroKey, 1) then R.dirty = true end
        SF('Отсечка, км/ч##sh7', 'g', 'shNitroSpd', 30.0, 400.0, '%.0f')
    end
    CB('Автозарядка при остановке##sh8', 'g', 'shCharge')
    UI.sep(); UI.sepNeed = false                    -- подпись и кнопка в одной строке
    imgui.Text(u8'Клавиша зарядки:'); imgui.SameLine()
    if UI.btn(S.listening == 'chargeVk' and 'Нажмите клавишу...##shbind' or 'Bind##shbind', 'ghost', 140, 28) and not S.listening and not S.run then lua_thread.create(S.capture) end
    imgui.SameLine(); imgui.Text('[' .. u8(S.keyName(S.chargeVk)) .. ']')
end

-- менеджер именных конфигов (правая колонка вкладки «Настройки»)
function CM.M:draw()
    local V, k = imgui.ImVec2, self.kind
    if not self.scanned then self:scan() end
    UI.note('Активный: ' .. (self.cur or 'нет'))
    local sel = self.selName
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, UI.vec(6, 6))
    imgui.SetNextItemWidth(-1)
    local open = imgui.BeginCombo('##rbsel' .. k, u8(sel or 'Нет сохранённых конфигов'))
    imgui.PopStyleVar()
    if open then
        for i, nm in ipairs(self.list) do
            if imgui.Selectable(u8(nm) .. '##rbitem' .. k .. i, nm == self.selName) then
                self.selName, self.del = nm, nil
                setBuf(self.buf, u8(nm), 128)
            end
        end
        imgui.EndCombo()
    end
    UI.note('Имя для сохранения')
    imgui.SetNextItemWidth(-1)
    imgui.InputText('##rbname' .. k, self.buf, ffi.sizeof(self.buf))
    local c1, c2 = UI.pair('Сохранить конфиг##' .. k, 'Загрузить конфиг##' .. k, 'accent')
    if c1 then
        local ok, nm = pcall(u8.decode, u8, ffi.string(self.buf))
        nm = ok and CM.clean(nm) or ''
        if nm == '' then nm = sel or '' end
        if nm == '' then self:say('Введите имя конфига', false)
        elseif self:save(nm) then self:say('Конфиг «' .. nm .. '» сохранён', true)
        else self:say('Не удалось сохранить конфиг', false) end
        -- имя в поле ввода после сохранения очищается
        pcall(imgui.StrCopy, self.buf, '')
        setBuf(self.buf, '', 128)
    end
    if c2 then
        if not sel then self:say('Выберите конфиг в списке', false)
        elseif self:load(sel) then self:say('Конфиг «' .. sel .. '» загружен', true)
        else self:say('Файл конфига не найден или повреждён', false) end
    end
    local armed = sel and self.del == sel and os.clock() < self.delT
    if UI.btn((armed and 'Нажмите ещё раз для удаления' or 'Удалить конфиг') .. '##' .. k, 'danger', -1, 32) then
        if not sel then self:say('Выберите конфиг в списке', false)
        elseif armed then
            self.del = nil
            if self:delete(sel) then self:say('Конфиг «' .. sel .. '» удалён', true)
            else self:say('Не удалось удалить конфиг', false) end
        else self.del, self.delT = sel, os.clock() + 3 end
    end
    if os.clock() < self.msgT then
        imgui.PushStyleColor(imgui.Col.Text, self.msgOk and UI.v.grn or UI.v.redtx)
        imgui.TextWrapped(u8(self.msg))
        imgui.PopStyleColor()
    end
end

-- конфиги цветов: только основной и второй акцент
CM.th = CM.new('th', CFGDIR .. '\\themes', function()
    return { color = R.skin.hex, color2 = R.skin.hex2 }
end, function(c)
    local h, h2, sk = tonumber(c.color), tonumber(c.color2), R.skin
    if not (h and h >= 0 and h <= 0xFFFFFF) then return false end
    sk.hex = math.floor(h)
    sk.hex2 = (h2 and h2 >= 0 and h2 <= 0xFFFFFF) and math.floor(h2) or nil
    sk.preset = 0
    for i, pr in ipairs(UI.skin.list) do
        if pr[2] == sk.hex and not sk.hex2 then sk.preset = i end
    end
    R.skinDirty, R.dirty = true, true
end)

-- правая колонка: статистика и действия
UI.right = {}
function UI.right.h()
    UI.stat('Статус:', tostring(R.st), nil, 'cyan', 'info', true)
    UI.stat('FPS:', tostring(R.fps), nil, nil, 'info')
    imgui.Dummy(UI.vec(0, 8))
    UI.cardTitle('cfg', 'КОНФИГИ')
    CM.th:draw()
end
function UI.right.f()
    for _, r in ipairs(RES.f) do
        UI.stat(r[2] .. ':', ('%d'):format(STATS.f[r[1]]), ('(+%d)'):format(SESS.f[r[1]]), nil, r[1])
    end
    UI.stat('Статус:', tostring(R.st), nil, 'cyan', 'info', true)
    imgui.Dummy(UI.vec(0, 2))
    startBtn('f')
    if UI.btn('Сбросить игнор грядок', 'danger', -1, 36) then F.black = {} end
end
function UI.right.m()
    for _, r in ipairs(RES.m) do
        UI.stat(r[2] .. ':', ('%d'):format(STATS.m[r[1]]), ('(+%d)'):format(SESS.m[r[1]]), nil, r[1])
    end
    UI.stat('Жил в поле зрения:', tostring(M.nOres), nil, nil, 'eye')
    UI.stat('Статус:', tostring(R.st), nil, 'cyan', 'info', true)
    imgui.Dummy(UI.vec(0, 2))
    startBtn('m')
    if UI.btn('Сбросить игнор жил', 'danger', -1, 36) then M.black = {} end
end
function UI.right.s()
    local on = S.run
    UI.stat('Статус:', on and ('Идёт к точке: ' .. tostring(S.target)) or 'Остановлен', nil, 'cyan', 'info', true)
    UI.stat('Anti-Admin:', C.g.anti[0] and 'ВКЛ' or 'ВЫКЛ', nil, nil, 'info')
    UI.stat('Авто-еда:', C.g.eat[0] and 'ВКЛ' or 'ВЫКЛ', nil, nil, 'info')
    UI.note('Настройки Anti-Admin и авто-еды - во вкладке «Настройки»')
    imgui.ProgressBar(S.ch.count / SH_TOTAL, UI.vec(-1, 0), S.ch.active and (S.ch.count .. '/' .. SH_TOTAL) or u8'зарядка не активна')
    local c1, c2 = UI.pair('Старт зарядки##shcs', 'Стоп зарядки##shce')
    if c1 then S.startCharge() end
    if c2 then S.stopCharge('Фарм: зарядка остановлена вручную') end
    imgui.Dummy(UI.vec(0, 2))
    if UI.go(on, '##shtog') then if on then S.stop() else S.start() end end
end
function UI.right.g()
    local M = CM.cfg
    M:draw()
    local armed = os.clock() < M.rstT
    if UI.btn(armed and 'Нажмите ещё раз для сброса' or 'Сбросить настройки', 'danger', -1, 32) then
        if armed then
            M.rstT = 0
            for sec, defs in pairs(C.def) do
                for k, d in pairs(defs) do C[sec][k][0] = d end
            end
            saveCfg()
            M:say('Параметры бота сброшены к значениям по умолчанию', true)
        else M.rstT = os.clock() + 3 end
    end
    if UI.btn('Сбросить статистику', 'danger', -1, 32) then
        for b in pairs(STATS) do
            for k in pairs(STATS[b]) do STATS[b][k], SESS[b][k] = 0, 0 end
        end
        saveCfg()
        M:say('Статистика сброшена', true)
    end
    UI.note('Конфиги настроек хранят только параметры бота (папка config\\RodinaBot\\settings). Цвета интерфейса - отдельные конфиги цветов во вкладке «Главное».')
end
UI.left = { h = uiMain, f = uiFarm, m = uiMine, s = uiShard, g = uiSettings }

local ZR = { a = {}, b = {}, purge = os.clock(), sx = {}, sy = {}, vis = {} }
local function ringPts(i, tag, cx, cy, cz, r)
    local cache = ZR[tag]
    local c = cache[i]
    if c and c.cx == cx and c.cy == cy and c.r == r then return c.p end
    local p = {}
    for k = 0, 35 do
        local a = k / 36 * 2 * math.pi
        local x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        local gz = cz - 0.9
        local ok, g = pcall(getGroundZFor3dCoord, x, y, cz + 0.5)
        if ok and type(g) == 'number' and g > -90 and math.abs(g - (cz - 0.9)) < 6 then gz = g + 0.05 end
        p[k + 1] = { x, y, gz }
    end
    cache[i] = { cx = cx, cy = cy, r = r, p = p }
    return p
end

local function drawRing(p, col)
    local n, sx, sy, vis = #p, ZR.sx, ZR.sy, ZR.vis
    for k = 1, n do
        local q = p[k]
        if isPointOnScreen(q[1], q[2], q[3], 0) then
            sx[k], sy[k] = convert3DCoordsToScreen(q[1], q[2], q[3])
            vis[k] = true
        else vis[k] = false end
    end
    for k = 1, n do
        local k2 = k % n + 1
        if vis[k] and vis[k2] then renderDrawLine(sx[k], sy[k], sx[k2], sy[k2], 2, col) end
    end
end

local function line3(x1, y1, z1, x2, y2, z2, col)
    if isPointOnScreen(x1, y1, z1, 0) and isPointOnScreen(x2, y2, z2, 0) then
        local ax, ay = convert3DCoordsToScreen(x1, y1, z1)
        local bx, by = convert3DCoordsToScreen(x2, y2, z2)
        renderDrawLine(ax, ay, bx, by, 2, col)
    end
end

local function zoneDrawLoop()
    while true do
        if C.win[0] and (#M.zones > 0 or #M.chs > 0) then
            wait(0)
            local now = os.clock()
            if now - ZR.purge > 60 then ZR.a, ZR.b = {}, {}; ZR.purge = now end
            local px, py = getCharCoordinates(PLAYER_PED)
            local r = C.m.zoneR[0]
            for i = 1, #M.zones do
                local z = M.zones[i]
                if dist2d(px, py, z[1], z[2]) < 120 then
                    drawRing(ringPts(i, 'a', z[1], z[2], z[3], r), 0xFFFF8C00)
                    drawRing(ringPts(i, 'b', z[1], z[2], z[3], r + ZONE_BUF), 0x90FFDC3C)
                end
            end
            for i = 1, #M.chs do
                local c = M.chs[i]
                if dist2d(px, py, c[1], c[2]) < 120 then
                    local x, y, z = c[1], c[2], c[3]
                    line3(x - 0.4, y, z, x + 0.4, y, z, 0xFFFF3030)
                    line3(x, y - 0.4, z, x, y + 0.4, z, 0xFFFF3030)
                    line3(x, y, z - 0.4, x, y, z + 0.4, 0xFFFF3030)
                    if isPointOnScreen(x, y, z, 0) then
                        local sx, sy = convert3DCoordsToScreen(x, y, z)
                        renderDrawBox(sx - 3, sy - 3, 6, 6, 0xFFFF3030)
                    end
                end
            end
        else
            wait(50)
        end
    end
end

function UI.frame()
    collectgarbage('step', 50)                       -- лёгкий инкрементальный GC, пока меню открыто
    if R.skinDirty then UI.skinApply() end
    local V, u = imgui.ImVec2, UI.u
    imgui.SetNextWindowSize(UI.vec(780, 600), imgui.Cond.FirstUseEver)
    UI.push()
    imgui.Begin('##RodinaBotWin', C.win, imgui.WindowFlags.NoTitleBar + imgui.WindowFlags.NoCollapse + imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
    local p, w, h = imgui.GetWindowPos(), imgui.GetWindowWidth(), imgui.GetWindowHeight()
    local dl, th = imgui.GetWindowDrawList(), imgui.GetTextLineHeight()

    -- ----- шапка -----
    local cx, cy = p.x + 39, p.y + 33
    dl:AddRectFilled(V(p.x + 20, p.y + 14), V(p.x + 58, p.y + 52), u.badge, 10)
    dl:AddRectFilled(V(cx - 9, cy - 5), V(cx + 9, cy + 8), u.cyan, 4)
    dl:AddRectFilled(V(cx - 12, cy), V(cx - 9, cy + 5), u.cyan, 1)
    dl:AddRectFilled(V(cx + 9, cy), V(cx + 12, cy + 5), u.cyan, 1)
    dl:AddLine(V(cx, cy - 5), V(cx, cy - 9), u.cyan, 2)
    dl:AddCircleFilled(V(cx, cy - 10), 1.8, u.cyan, 8)
    dl:AddCircleFilled(V(cx - 4, cy + 1), 2.2, u.badge, 10)
    dl:AddCircleFilled(V(cx + 4, cy + 1), 2.2, u.badge, 10)
    local title = u8'RodinaBot V 1.0 Beta'
    dl:AddText(V(p.x + 70, p.y + 15), u.txt, title)
    dl:AddText(V(p.x + 70.6, p.y + 15), u.txt, title)
    local tw = imgui.CalcTextSize(title).x
    dl:AddCircleFilled(V(p.x + 70 + tw + 14, p.y + 22), 3.5, UI.u32(0x22C55E), 12)
    dl:AddText(V(p.x + 70, p.y + 35), u.mut, u8'Объединение всех ботов')
    imgui.SetCursorPos(V(w - 56, 17))
    if imgui.InvisibleButton('##rbclose', UI.vec(32, 32)) then C.win[0] = false end
    local xc = V(p.x + w - 40, p.y + 33)
    dl:AddCircleFilled(xc, 16, imgui.IsItemHovered() and u.rowhi or u.card, 24)
    dl:AddCircle(xc, 16, u.bd2, 24, 1)
    dl:AddLine(V(xc.x - 4.5, xc.y - 4.5), V(xc.x + 4.5, xc.y + 4.5), u.lab, 1.8)
    dl:AddLine(V(xc.x - 4.5, xc.y + 4.5), V(xc.x + 4.5, xc.y - 4.5), u.lab, 1.8)
    dl:AddLine(V(p.x, p.y + 66), V(p.x + w, p.y + 66), u.bd)

    -- ----- вкладки -----
    dl:AddRectFilled(V(p.x, p.y + 67), V(p.x + w, p.y + 120), u.bar)
    dl:AddLine(V(p.x, p.y + 120), V(p.x + w, p.y + 120), u.bd)
    local nt = #UI.tabs
    local pw = (w - 32 - 8 * (nt - 1)) / nt
    for i = 1, nt do
        local tx = 16 + (i - 1) * (pw + 8)
        imgui.SetCursorPos(V(tx, 74))
        if imgui.InvisibleButton('##rbtab' .. i, V(pw, 38)) then UI.tab = i end
        local hov, act = imgui.IsItemHovered(), UI.tab == i
        local a = V(p.x + tx, p.y + 74)
        local b = V(a.x + pw, a.y + 38)
        if act then
            dl:AddRectFilled(a, b, u.accbg, 8)
            dl:AddRect(a, b, u.accbd, 8)
            dl:AddLine(V(a.x + 12, b.y - 1.5), V(b.x - 12, b.y - 1.5), u.acc, 2)
        elseif hov then
            dl:AddRectFilled(a, b, u.row, 8)
        end
        local nm = UI.tabs[i]
        local sx = a.x + (pw - imgui.CalcTextSize(nm[3]).x - 26) / 2
        local col = act and u.cyan or (hov and u.txt or u.mut)
        UI.icon(nm[1], sx + 8, a.y + 19, col)
        dl:AddText(V(sx + 26, a.y + (38 - th) / 2), act and u.txt or col, nm[3])
    end

    -- ----- тело: две колонки -----
    local key = UI.keys[UI.tab]
    local ct = UI.ct[key]
    local bodyY, gap = 134, 14
    local lw = math.floor((w - 32 - gap) / 2)
    local rw = w - 32 - gap - lw
    local fh = 30                                  -- нижняя тёмная панель с подписью
    local ch = math.max(120, h - bodyY - 32 - fh - 8)
    local hy = 32                                  -- высота заголовков над карточками (на вкладке «Главное» их нет)
    if key == 'h' then
        hy = 0
        ch = ch + 32
    else
        imgui.SetCursorPos(V(18, bodyY))
        imgui.SetWindowFontScale(1.15)
        imgui.Text(u8'Управление')
        imgui.SetWindowFontScale(1.0)
        imgui.SetCursorPos(V(16 + lw + gap + 2, bodyY))
        imgui.SetWindowFontScale(1.15)
        imgui.Text(u8(key == 'g' and 'Сохранение' or 'Статистика и Действия'))
        imgui.SetWindowFontScale(1.0)
    end

    imgui.SetCursorPos(V(16, bodyY + hy))
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, UI.vec(14, 12))
    imgui.BeginChild('##rbL', V(lw, ch), true, imgui.WindowFlags.NoMove)
    imgui.PopStyleVar()
    UI.cardTitle(ct[1], ct[2])
    UI.sepOn, UI.sepNeed = (key == 'f' or key == 'm' or key == 's'), false
    imgui.PushItemWidth(math.max(80, (lw - 28) * 0.5))
    UI.left[key]()
    imgui.PopItemWidth()
    UI.sepOn = false
    imgui.EndChild()

    imgui.SetCursorPos(V(16 + lw + gap, bodyY + hy))
    imgui.PushStyleVarVec2(imgui.StyleVar.WindowPadding, UI.vec(14, 12))
    imgui.BeginChild('##rbR', V(rw, ch), true, imgui.WindowFlags.NoMove)
    imgui.PopStyleVar()
    UI.cardTitle(ct[4] or 'chart', ct[3])
    UI.right[key]()
    imgui.EndChild()

    local fy = p.y + h - fh
    dl:AddLine(V(p.x + 14, fy), V(p.x + w - 14, fy), u.bd)
    local wm = 'by XStyle teams'
    local wsz = imgui.CalcTextSize(wm)
    dl:AddText(V(p.x + (w - wsz.x) / 2, fy + (fh - wsz.y) / 2), UI.u32(UI.p.mut, 0.45), wm)

    imgui.End()
    UI.pop()
end

local rbFrame = imgui.OnFrame(function() return C.win[0] end, function() UI.frame() end)
-- курсор ведёт mimgui: курсор рисуется только пока меню открыто; управление игроком не перехватываем
rbFrame.HideCursor = false
rbFrame.LockPlayer = false
-- следим за открытием/закрытием меню: сбрасываем кэш списков конфигов (подхватим внешние изменения файлов)
local rbWasOpen = false

-- ===== Автообновление (фоновое) =====
-- При старте качает update.json, сравнивает version с thisScript().version и при отличии
-- ставит новый .lua (через временный файл) и перезагружает скрипт. Всё в одной таблице UPD.
local UPD = {
    JSON_URL = 'JSON_URL = 'https://raw.githubusercontent.com/rodina-bot-scripts/rodina-bot/main/update.json',',
    TMP_JSON = DIR .. '\\rodina_update.json.tmp',
    TMP_LUA  = DIR .. '\\rodina_update.lua.tmp',   -- не .lua, чтобы MoonLoader не принял его за скрипт
}

function UPD.log(t) print('[RB Update] ' .. t) end

function UPD.readFile(p)
    local f = io.open(p, 'rb')
    if not f then return nil end
    local s = f:read('*a'); f:close()
    return s
end

-- Скачивает url в path (с ?t=os.time() против кэша). Вызывать только из lua_thread (использует wait).
function UPD.fetch(url, path, timeout)
    local okMl, ml = pcall(require, 'moonloader')
    if not okMl or not ml.download_status then return false end
    os.remove(path)
    url = url .. (url:find('?', 1, true) and '&t=' or '?t=') .. os.time()
    local done = false
    downloadUrlToFile(url, path, function(_, status)
        if status == ml.download_status.STATUSEX_ENDDOWNLOAD then done = true end
    end)
    local t0 = os.clock()
    while not done and os.clock() - t0 < timeout do wait(50) end
    return done and doesFileExist(path)
end

function UPD.check()
    if not doesDirectoryExist(DIR) then createDirectory(DIR) end

    -- 1) update.json
    if not UPD.fetch(UPD.JSON_URL, UPD.TMP_JSON, 20) then return UPD.log('update.json: download failed') end
    local raw = UPD.readFile(UPD.TMP_JSON)
    os.remove(UPD.TMP_JSON)
    local okJ, info = pcall(decodeJson, raw or '')
    if not okJ or type(info) ~= 'table' then return UPD.log('update.json: bad format') end

    local newVer = info.version ~= nil and tostring(info.version) or ''
    local url = type(info.url) == 'string' and info.url or ''
    if newVer == '' or not url:match('^https?://') then return UPD.log('update.json: no version/url') end

    local curVer = tostring(thisScript().version)
    if newVer == curVer then return end

    -- 2) новый .lua во временный файл + проверки
    if not UPD.fetch(url, UPD.TMP_LUA, 60) then return UPD.log('script: download failed') end
    local data = UPD.readFile(UPD.TMP_LUA)
    if not data or #data == 0 then return UPD.log('script: empty file') end
    if not data:find('script_name', 1, true) then return UPD.log('script: no script_name, skipped') end
    -- доп. защита от битой/обрезанной загрузки и от бесконечной перезагрузки:
    if not loadstring(data) then return UPD.log('script: syntax check failed, skipped') end
    local fileVer = data:match("script_version%s*%(%s*['\"]([^'\"]+)['\"]%s*%)")
    if fileVer ~= newVer then return UPD.log('script: script_version in file differs from update.json, skipped') end

    -- 3) перезапись текущего файла (при ошибке записи возвращаем старое содержимое)
    local path = thisScript().path
    local old = UPD.readFile(path)
    local f = io.open(path, 'wb')
    if not f then return UPD.log('cannot open ' .. path .. ' for writing') end
    local okW = f:write(data)
    f:close()
    if not okW then
        if old then local r = io.open(path, 'wb'); if r then r:write(old); r:close() end end
        return UPD.log('write failed, old version restored')
    end

    -- 4) уборка, уведомление, перезагрузка
    os.remove(UPD.TMP_LUA)
    msg('Скрипт обновлён: v' .. curVer .. ' -> v' .. newVer .. '. Перезагрузка...')
    wait(1000)
    thisScript():reload()
end

function UPD.run()
    wait(3000)   -- даём игре/SAMP спокойно загрузиться
    local ok, err = pcall(UPD.check)
    if not ok then UPD.log('error: ' .. tostring(err)) end
    os.remove(UPD.TMP_JSON); os.remove(UPD.TMP_LUA)
end

-- ===== Main =====
function main()
    while not isSampAvailable() do wait(100) end
    loadCfg()
    CM.cfg:autoLoad()
    CM.th:autoLoad()
    math.randomseed(os.time())

    local function cmd(name, fn)
        if sampRegisterChatCommand(name, fn) == false then msg('Команда /' .. name .. ' занята другим скриптом!') end
    end
    local function toggle() C.win[0] = not C.win[0] end
    cmd('rfbot', toggle); cmd('farm', toggle); cmd('mx', toggle)

    cmd('rbzone', function(arg)
        local a = tostring(arg or ''):lower():match('^%s*(%S*)')
        if a == 'clear' then
            M.zones = {}; saveCfg()
            msg('Зоны-препятствия очищены')
            return
        end
        local x, y, z = getCharCoordinates(PLAYER_PED)
        M.zones[#M.zones + 1] = { x, y, z }; saveCfg()
        msg('Зона-препятствие #' .. #M.zones .. ' сохранена')
    end)
    cmd('rbchs', function(arg)
        local a = tostring(arg or ''):lower():match('^%s*(%S*)')
        if a == 'clear' then
            M.chs = {}; saveCfg()
            msg('ЧС спавна жил очищен')
            return
        end
        local x, y, z = getCharCoordinates(PLAYER_PED)
        M.chs[#M.chs + 1] = { x, y, z }; saveCfg()
        msg('Точка ЧС жил #' .. #M.chs .. ' сохранена')
    end)

    lua_thread.create(botLoop)
    lua_thread.create(S.loop)
    lua_thread.create(zoneDrawLoop)
    lua_thread.create(UPD.run)   -- фоновая проверка обновлений

    -- FPS, приём результатов Telegram (каждые 50 мс), long-poll, автосохранение, подсчёт жил, GC
    lua_thread.create(function()
        if C.g.tg[0] and HAVE_TG then
            local x, k = screen('main')
            tgSend(u8'Скрипт запущен\n' .. x, k)
        end
        local n, t0, lastPump, lastPoll, lastGc, lastCnt = 0, os.clock(), 0, 0, os.clock(), 0
        while true do
            wait(0)
            n = n + 1
            local now = os.clock()
            if now - t0 >= 1 then R.fps = math.floor(n / (now - t0) + 0.5); n, t0 = 0, now end
            if now - lastPump >= 0.05 then
                lastPump = now
                tgPump()
                if HAVE_TG and C.g.tg[0] and ffi.string(C.tok) ~= '' and now - lastPoll >= 0.2 then
                    lastPoll = now
                    pollTg()
                end
            end
            if now - lastCnt >= 1 then
                lastCnt = now
                local c = 0
                for _ in pairs(M.ores) do c = c + 1 end
                M.nOres = c
            end
            if R.dirty and now - R.lastSave > 60 then saveCfg() end
            if now - lastGc > 5 then lastGc = now; collectgarbage('step', 100) end   -- без полной сборки: нет рывков FPS
            if C.win[0] ~= rbWasOpen then
                rbWasOpen = C.win[0]
                if rbWasOpen then CM.cfg.scanned, CM.th.scanned = false, false end
            end
        end
    end)

    msg('Rodina Bot загружен! Меню: /rfbot')
    if not HAVE_TG then msg('Нет effil/requests - Telegram отключён') end
    wait(-1)
end

function onScriptTerminate(scr, quit)
    if scr == thisScript() then
        saveCfg()
        pcall(S.releaseAll)
        pcall(function()
            if R.lmb then user32.mouse_event(0x0004, 0, 0, 0, 0) end
            setGameKeyState(1, 0); setGameKeyState(16, 0); setGameKeyState(14, 0)
        end)
        if TG.w then pcall(function() TG.w:cancel() end) end
        if TG.wp then pcall(function() TG.wp:cancel() end) end
    end
end
