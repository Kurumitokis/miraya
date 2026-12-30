--!nocheck
--[[
    ============================================================================
    FIND THE ANOMALY - CODEX, TEMPLATE-AWARE ANOMALY RADAR & TELEMETRY SUITE
    ============================================================================
    Repository-ready, single-file Luau script:
      - Complete 83-entry Anomaly Codex (Id, Name, Category, Clue, Tip, Limited)
      - Safe, non-blocking UI mounting (gethui -> CoreGui--!nocheck
--[[
    ============================================================================
    FIND THE ANOMALY - CODEX, ANIMATION/RIG RADAR & TELEMETRY SUITE
    ============================================================================
    Repository-ready, single-file Luau script grounded in verified client code:
      - Complete 83-entry Anomaly Codex (Id, Name, Category, Clue, Tip, Limited)
      - Safe UI mounting (gethui -> CoreGui -> PlayerGui) & scoped car scanning
      - Car-scoped Passengers scanner (workspace.Runs.<Run>.<Car>.Passengers["..."])
      - Baseline template fingerprinting (ReplicatedStorage.Preload.Passenger.Passenger)
      - Strict Anomaly-Only Glow (NearSound never auto-glows):
          1. Direct AnimationTrack Act_* IDs on Animator (Act_LongNeck, Act_Folded,
             Act_ArmBend, Act_HeadTurnL/R, Act_Lunge, Act_Stand, Act_Stretch, Act_FaintL/R)
          2. Prop & client state checks (NoWatch, Runs.Notebook.NameWrite, LiveFeed tag,
             NightmareDust, flipped prop Weld.C0, explicit attributes/tags)
          3. Head.FakeHead & car-consensus outlier checks (Translucent, ThirdArm,
             LongArm/Limbs, TallHead/BalloonHead, LongNeck, HeadTurn/CeilingBend,
             Backwards/Hover, Motor6D C0.Position & same-Idle pose outliers)
      - Live UI Alert Banner + Tab Badge + One-Click Diagnostic Dump

    Usage (GitHub Raw):
      loadstring(game:HttpGet("https://raw.githubusercontent.com/Kurumitokis/miraya/refs/heads/main/find-the-anomaly-repo/Main.lua"))()

    Controls:
      - Toggle UI: RightShift (or getgenv().FTA_Hub.ToggleUI())
      - Unload:    getgenv().FTA_Hub.Unload()
    ============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env.FTA_Hub_Cleanup) == "function" then
    pcall(env.FTA_Hub_Cleanup)
end

local LocalPlayer = Players.LocalPlayer

-- ============================================================================
-- 1. CONFIGURATION & VERIFIED ANIMATION TABLES
-- ============================================================================
local CONFIG = {
    ToggleKey = Enum.KeyCode.RightShift,
    AutoHighlight = true,
    ShowAudioSensorsInList = false, -- NearSound is shared audio (pen clicks, etc.); never auto-glows
    EnableRigOutlierChecks = true,
    ScanIntervalSeconds = 0.45,
    HighlightMaxActive = 24,
    DedupeWindow = 0.4,
    ReplayCooldown = 0.25,
    OutputFile = "FTA_Telemetry.json",
    DebugFile = "FTA_RunsDebug.txt",
    WaitTimeout = 30,
}

local CATEGORY_COLORS = {
    ["Distorted Limb"] = Color3.fromRGB(255, 108, 92),
    ["Illogical Motion"] = Color3.fromRGB(255, 194, 72),
    ["Supernatural"] = Color3.fromRGB(168, 120, 255),
    ["Event"] = Color3.fromRGB(72, 198, 255),
    ["Sensor"] = Color3.fromRGB(130, 145, 170),
    ["Default"] = Color3.fromRGB(140, 175, 255),
}

-- Verified Act_* Animation IDs from the game's Passenger Pose/Animation module
local ACT_ANIM_TO_CODEX = {
    ["123923172561907"] = { Id = "LongNeck", Label = "Act_LongNeck" },
    ["127419995806448"] = { Id = "Folded", Label = "Act_Folded" },
    ["89499953535408"]  = { Id = "ArmBend", Label = "Act_ArmBend" },
    ["99194793176850"]  = { Id = "HeadTurn", Label = "Act_HeadTurnL" },
    ["129147227449553"] = { Id = "HeadTurn", Label = "Act_HeadTurnR" },
    ["123694646993095"] = { Id = "Follower", Label = "Act_Lunge" },
    ["86843410866814"]  = { Id = "StandDark", Label = "Act_Stand" },
    ["92803412992235"]  = { Id = "HandsStretch", Label = "Act_Stretch" },
    ["120430433904793"] = { Id = "SleepDrop", Label = "Act_FaintL" },
    ["113073995327202"] = { Id = "SleepDrop", Label = "Act_FaintR" },
    ["110116341427908"] = { Id = "SleepDrop", Label = "Act_LeanR" },
    ["115871204614276"] = { Id = "SleepDrop", Label = "Act_LeanL" },
}

-- Verified normal Idle_* Animation IDs (never flagged on their own)
local NORMAL_IDLE_ANIM_IDS = {
    ["127870035524244"] = true, -- Idle_TalkR
    ["70385753367099"]  = true, -- Idle_SleepL
    ["132266731467564"] = true, -- Idle_TalkL
    ["93626683056534"]  = true, -- Idle_Read
    ["70531150057403"]  = true, -- Idle_SleepR
    ["124392800596521"] = true, -- Idle_Still
    ["90135889293880"]  = true, -- Idle_Phone
    ["77738853140030"]  = true, -- Idle_Pen
    ["85463991418304"]  = true, -- Idle_Newspaper
    ["123361094690831"] = true, -- Idle_Coffee
    ["85613145107955"]  = true, -- Idle_Pole
    ["98536606205367"]  = true, -- Idle_PhoneCall
    ["99815858937365"]  = true, -- Idle_ArmsCrossed
    ["90227161575718"]  = true, -- Idle_Headphones
    ["76017339223312"]  = true, -- Idle_Drum
    ["102441865424787"] = true, -- Idle_Bag
    ["108906464288490"] = true, -- Idle_Ticket
    ["137734301037779"] = true, -- Idle_Watch
    ["99774053079638"]  = true, -- Idle_Ceiling
    ["139749385289445"] = true, -- Idle_WindowLean
    ["110859678469109"] = true, -- Idle_Rummage
    ["139326226025353"] = true, -- Idle_HeadInHands
    ["75574426502981"]  = true, -- Idle_Notebook
    ["118186226977484"] = true, -- Idle_Sandwich
    ["92453456651699"]  = true, -- Idle_LegsCrossed
    ["72334054531122"]  = true, -- Idle_RubEyes
    ["77729835203323"]  = true, -- Idle_ElbowsKnees
}

-- ============================================================================
-- 2. ANOMALY CODEX (83 VERIFIED ENTRIES)
-- ============================================================================
local ANOMALY_DB = {
    {
        Id = "HeadTurn",
        Name = "Owl Neck",
        Category = "Distorted Limb",
        Clue = "Some necks turn further than they should.",
        Tip = "Heads only turn so far."
    },
    {
        Id = "LongNeck",
        Name = "The Stretcher",
        Category = "Distorted Limb",
        Clue = "Watch the gap between collar and head.",
        Tip = "Mind the gap between collar and head."
    },
    {
        Id = "Folded",
        Name = "Folded Man",
        Category = "Distorted Limb",
        Clue = "Legs belong on the floor.",
        Tip = "Where are their legs?"
    },
    {
        Id = "ArmBend",
        Name = "Backhand",
        Category = "Distorted Limb",
        Clue = "Shoulders only bend one way.",
        Tip = "Shoulders bend one way. Check them."
    },
    {
        Id = "Twitch",
        Name = "The Twitcher",
        Category = "Distorted Limb",
        Clue = "Nervous? Or broken?",
        Tip = "Watch for a sudden twitch."
    },
    {
        Id = "Watcher",
        Name = "The Watcher",
        Category = "Illogical Motion",
        Clue = "It only moves when you look away.",
        Tip = "Look away. Then look back."
    },
    {
        Id = "Mirror",
        Name = "Copycat",
        Category = "Illogical Motion",
        Clue = "Turn your head. Does someone follow?",
        Tip = "Turn your head. Who follows?"
    },
    {
        Id = "BackwardPhone",
        Name = "Wrong Screen",
        Category = "Illogical Motion",
        Clue = "Who reads a screen facing away?",
        Tip = "Which way do the screens face?"
    },
    {
        Id = "Stutter",
        Name = "Lag",
        Category = "Supernatural",
        Clue = "Reality skips a frame.",
        Tip = "Someone skips like a glitch."
    },
    {
        Id = "Teleport",
        Name = "Seat Thief",
        Category = "Supernatural",
        Clue = "Weren\'t they sitting somewhere else?",
        Tip = "Remember who sat where."
    },
    {
        Id = "Smile",
        Name = "The Grin",
        Category = "Supernatural",
        Clue = "Faces don\'t appear out of nowhere.",
        Tip = "Study every face."
    },
    {
        Id = "Hover",
        Name = "Levitator",
        Category = "Supernatural",
        Clue = "Everyone sits on the seat. Almost.",
        Tip = "Look under them."
    },
    {
        Id = "LongArm",
        Name = "Long Reach",
        Category = "Distorted Limb",
        Clue = "Count where the fingertips end.",
        Tip = "One arm is longer than it should be."
    },
    {
        Id = "Whisper",
        Name = "The Murmur",
        Category = "Supernatural",
        Clue = "Nobody here is talking. Listen anyway.",
        Tip = "Stand still. Listen."
    },
    {
        Id = "Pale",
        Name = "Cold Skin",
        Category = "Supernatural",
        Clue = "Some passengers look drained of life.",
        Tip = "Someone looks lifeless."
    },
    {
        Id = "NoReflection",
        Name = "No Reflection",
        Category = "Supernatural",
        Clue = "Check the windows. Everyone shows up in the glass. Almost everyone.",
        Tip = "Check the windows."
    },
    {
        Id = "PhoneFace",
        Name = "Caller ID",
        Category = "Supernatural",
        Clue = "Look at what\'s on their screen.",
        Tip = "Peek at their screens."
    },
    {
        Id = "UpsideCall",
        Name = "Wrong Way Up",
        Category = "Illogical Motion",
        Clue = "Which end goes to the ear?",
        Tip = "How are the phones held?"
    },
    {
        Id = "EndlessSip",
        Name = "Bottomless Cup",
        Category = "Illogical Motion",
        Clue = "That\'s a very long sip.",
        Tip = "That sip is taking too long."
    },
    {
        Id = "NoShrink",
        Name = "Endless Lunch",
        Category = "Illogical Motion",
        Clue = "Every other sandwich gets smaller.",
        Tip = "Does the food ever shrink?"
    },
    {
        Id = "PoleWrap",
        Name = "Boneless Grip",
        Category = "Distorted Limb",
        Clue = "Hands hold poles. They don\'t wrap around them.",
        Tip = "Look at the hands on the poles."
    },
    {
        Id = "NoWatch",
        Name = "Phantom Watch",
        Category = "Illogical Motion",
        Clue = "Checking the time on what?",
        Tip = "Check their wrists."
    },
    {
        Id = "HandsStretch",
        Name = "Long Grief",
        Category = "Distorted Limb",
        Clue = "Hands should stay on the head they\'re holding.",
        Tip = "Trace the hands back to the head."
    },
    {
        Id = "DeepBag",
        Name = "Bottomless Bag",
        Category = "Distorted Limb",
        Clue = "How deep does that bag go?",
        Tip = "How deep does that hand go?"
    },
    {
        Id = "ArmsThrough",
        Name = "Through and Through",
        Category = "Distorted Limb",
        Clue = "Folded hands rest on the stomach. Not inside it.",
        Tip = "Where do the folded hands end up?"
    },
    {
        Id = "PageTurn",
        Name = "Self-Reading Paper",
        Category = "Supernatural",
        Clue = "Pages need hands to turn.",
        Tip = "Who\'s turning the pages?"
    },
    {
        Id = "NameNotebook",
        Name = "Familiar Handwriting",
        Category = "Supernatural",
        Clue = "Read what they\'re writing. It\'s about you.",
        Tip = "Read what they\'re writing."
    },
    {
        Id = "Translucent",
        Name = "See-Through",
        Category = "Supernatural",
        Clue = "Can you see the seat through them?",
        Tip = "Look through the passengers."
    },
    {
        Id = "PenSpin",
        Name = "Click Click Click",
        Category = "Supernatural",
        Clue = "Get close. Listen to the pen.",
        Tip = "Get close to the pens. Listen."
    },
    {
        Id = "FloatBook",
        Name = "Weightless Read",
        Category = "Supernatural",
        Clue = "Books rest in hands.",
        Tip = "What\'s holding that book up?"
    },
    {
        Id = "BreathingBag",
        Name = "Breathing Luggage",
        Category = "Supernatural",
        Clue = "Bags don\'t breathe.",
        Tip = "Keep an eye on the bags."
    },
    {
        Id = "CeilingBend",
        Name = "Look Up",
        Category = "Distorted Limb",
        Clue = "Staring at the ceiling is fine. Seeing your own back isn\'t.",
        Tip = "Heads shouldn\'t bend back that far."
    },
    {
        Id = "BalloonHead",
        Name = "Balloon Head",
        Category = "Distorted Limb",
        Clue = "Heads don\'t breathe.",
        Tip = "Watch the heads. One swells."
    },
    {
        Id = "SleepDrop",
        Name = "Dead Asleep",
        Category = "Distorted Limb",
        Clue = "Heads nod. They don\'t fall.",
        Tip = "Look closer at the sleepers."
    },
    {
        Id = "HeadphoneScream",
        Name = "Bad Playlist",
        Category = "Supernatural",
        Clue = "What are they listening to? Get closer.",
        Tip = "Lean in to the headphones."
    },
    {
        Id = "UprightReflection",
        Name = "Straight Reflection",
        Category = "Supernatural",
        Clue = "Asleep in the seat, wide awake in the glass.",
        Tip = "Compare sleepers to their reflections."
    },
    {
        Id = "BackFace",
        Name = "Back of the Head",
        Category = "Supernatural",
        Clue = "Check the reflection behind them.",
        Tip = "Check the glass behind them."
    },
    {
        Id = "FaceSlide",
        Name = "Wandering Face",
        Category = "Supernatural",
        Clue = "Faces stay on the front of heads.",
        Tip = "Faces should stay put."
    },
    {
        Id = "WideMouth",
        Name = "Ear to Ear",
        Category = "Supernatural",
        Clue = "Some smiles go too far.",
        Tip = "Look closely at the smiles."
    },
    {
        Id = "HeadFollow",
        Name = "Sudden Stare",
        Category = "Illogical Motion",
        Clue = "Every few seconds, a head snaps toward you.",
        Tip = "Watch for a head that snaps."
    },
    {
        Id = "NeckJut",
        Name = "Neck Out",
        Category = "Distorted Limb",
        Clue = "Heads stay on top of necks.",
        Tip = "Check how heads sit on necks."
    },
    {
        Id = "ReflectionLook",
        Name = "Watching Glass",
        Category = "Supernatural",
        Clue = "Their reflection is looking at you.",
        Tip = "Where are the reflections looking?"
    },
    {
        Id = "ReflectionFace",
        Name = "Glass Face",
        Category = "Supernatural",
        Clue = "A face in the window that belongs to no one.",
        Tip = "Watch the glass beside them."
    },
    {
        Id = "ThirdArm",
        Name = "Extra Hand",
        Category = "Distorted Limb",
        Clue = "Count the arms.",
        Tip = "Count the arms."
    },
    {
        Id = "BackKnees",
        Name = "Wrong Knees",
        Category = "Distorted Limb",
        Clue = "Knees bend one way.",
        Tip = "Knees bend one way."
    },
    {
        Id = "WristSpin",
        Name = "Loose Wrist",
        Category = "Distorted Limb",
        Clue = "Watch the hands closely.",
        Tip = "Watch the wrists."
    },
    {
        Id = "Backwards",
        Name = "Wrong Way Round",
        Category = "Illogical Motion",
        Clue = "Seats face one way.",
        Tip = "Who\'s facing the wrong way?"
    },
    {
        Id = "LongLimbs",
        Name = "Uneven",
        Category = "Distorted Limb",
        Clue = "Compare their arms. Then their legs.",
        Tip = "One arm and one leg are longer than the others."
    },
    {
        Id = "SoulLeak",
        Name = "Out of Body",
        Category = "Supernatural",
        Clue = "Something keeps trying to leave them.",
        Tip = "Something rises out of them."
    },
    {
        Id = "StandDark",
        Name = "Night Stand",
        Category = "Supernatural",
        Clue = "Watch them when the lights go out.",
        Tip = "Watch them when the lights die."
    },
    {
        Id = "DarkVisible",
        Name = "Afterglow",
        Category = "Supernatural",
        Clue = "In the dark, nobody should be visible.",
        Tip = "Nobody should be visible in the dark."
    },
    {
        Id = "GlowEyes",
        Name = "Night Eyes",
        Category = "Supernatural",
        Clue = "Look for eyes in the dark.",
        Tip = "When the lights go out, look for glowing eyes."
    },
    {
        Id = "DarkPose",
        Name = "Shuffle",
        Category = "Supernatural",
        Clue = "Remember how they sat before the lights went out.",
        Tip = "Memorize poses before the blackout."
    },
    {
        Id = "Ev_SixSeven",
        Name = "Off Beat",
        Category = "Event",
        Clue = "67 event. One of them can\'t do the gesture right.",
        Tip = "Watch the gestures."
    },
    {
        Id = "Ev_Run",
        Name = "The Runner",
        Category = "Event",
        Clue = "RUN event. Get distance, turn around, shoot.",
        Tip = "Back off, turn, shoot."
    },
    {
        Id = "Ev_Empty",
        Name = "Ceiling Crawler",
        Category = "Event",
        Clue = "Empty or not? Look up.",
        Tip = "Look up."
    },
    {
        Id = "Ev_Ticket",
        Name = "Fare Dodger",
        Category = "Event",
        Clue = "Ticket check. One of them does not like being asked.",
        Tip = "Watch who the conductor stops at. Then you have 10 seconds."
    },
    {
        Id = "Ev_Follower",
        IndexHidden = true,
        Name = "The Ambush",
        Category = "Event",
        Clue = "One of them is only waiting. At any moment it snaps and lunges at someone, watched or not.",
        Tip = "Shoot the one that lunges before it reaches anyone."
    },
    {
        Id = "Ev_Parasite",
        IndexHidden = true,
        Name = "Hitchhiker",
        Category = "Event",
        Clue = "It never stays in one body. Watch where it lands.",
        Tip = "Shoot the body it is in right now."
    },
    {
        Id = "Ev_Decouple",
        IndexHidden = true,
        Name = "Loose End",
        Category = "Event",
        Clue = "The car splits in two. Something stands on the half that is leaving.",
        Tip = "Shoot it before the timer runs out."
    },
    {
        Id = "Ev_Brake",
        IndexHidden = true,
        Name = "Dead Stop",
        Category = "Event",
        Clue = "Emergency brake. You wake up on the floor. Something is running at you.",
        Tip = "Mash to get up, then shoot."
    },
    {
        Id = "Ev_Birthday",
        Name = "Uninvited",
        Category = "Event",
        Clue = "Birthday event. Everyone claps. Except one.",
        Tip = "Who isn\'t clapping?"
    },
    {
        Id = "Ev_Clones",
        Name = "Misprint",
        Category = "Event",
        Clue = "Clones event. Find the one detail that\'s different.",
        Tip = "Spot the one difference."
    },
    {
        Id = "Ev_NightShift",
        Name = "Light Sleeper",
        Category = "Event",
        Clue = "Night Shift event. Walk past them. One head follows you.",
        Tip = "Walk past the sleepers. Watch their heads."
    },
    {
        Id = "Ev_Frozen",
        Name = "Still Breathing",
        Category = "Event",
        Clue = "Frozen event. Time stopped. One chest still moves.",
        Tip = "One chest still moves."
    },
    {
        Id = "Ev_Doppelganger",
        Name = "Doppelganger",
        Category = "Event",
        Clue = "It\'s wearing your face.",
        Tip = "That face looks familiar."
    },
    {
        Id = "Ev_Mannequins",
        Name = "Display Model",
        Category = "Event",
        Clue = "Mannequins event. Plastic doesn\'t breathe.",
        Tip = "One mannequin is breathing."
    },
    {
        Id = "TallHead",
        Name = "Tall Order",
        Category = "Distorted Limb",
        Clue = "Heads only grow so tall.",
        Tip = "Check how tall the heads are."
    },
    {
        Id = "BagHand",
        Name = "Carry-On",
        Category = "Supernatural",
        Clue = "Something in that bag wants out.",
        Tip = "Watch the bags. Something reaches out."
    },
    {
        Id = "LiveFeed",
        Name = "Live Feed",
        Category = "Supernatural",
        Clue = "Look at their screen. You\'re on it.",
        Tip = "Peek at the phones. Who\'s filming you?"
    },
    {
        Id = "LegSwap",
        Name = "Leg Swap",
        Category = "Illogical Motion",
        Clue = "Crossed legs don\'t switch by themselves.",
        Tip = "Watch the crossed legs."
    },
    {
        Id = "ReversedPen",
        Name = "Wrong End",
        Category = "Illogical Motion",
        Clue = "Which end of the pen touches the paper?",
        Tip = "How are the pens held?"
    },
    {
        Id = "UpsideCoffee",
        Name = "Upside Cup",
        Category = "Illogical Motion",
        Clue = "That cup is upside down. Where\'s the spill?",
        Tip = "Check how the cups are held."
    },
    {
        Id = "UpsidePaper",
        Name = "Topsy-Turvy",
        Category = "Illogical Motion",
        Clue = "¿sᴉɥʇ pɐǝɹ noʎ uɐƆ",
        Tip = "Check how the newspapers are held."
    },
    {
        Id = "ColdBreath",
        Name = "Cold Breath",
        Category = "Supernatural",
        Clue = "Nobody\'s breath should show in a warm car.",
        Tip = "Watch for breath in the air.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Gingerbread",
        Name = "Second Helping",
        Category = "Illogical Motion",
        Clue = "Every cookie gets smaller. One never does.",
        Tip = "Does every cookie shrink?",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "PocketSnowman",
        Name = "Pocket Snowman",
        Category = "Illogical Motion",
        Clue = "A toy snowman should never look back at you.",
        Tip = "Look away, then check the snowmen.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "BoilingCup",
        Name = "Boiling Cup",
        Category = "Illogical Motion",
        Clue = "Nobody sips a drink that is still boiling.",
        Tip = "Look into the cups of cocoa.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "WrongYear",
        Name = "Wrong Year",
        Category = "Illogical Motion",
        Clue = "Every party hat shows the new year. One is a year ahead.",
        Tip = "Read the year on every party hat.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "FrostTouch",
        Name = "Frost Touch",
        Category = "Supernatural",
        Clue = "A warm hand should never freeze the pole it holds.",
        Tip = "Watch the poles where people hold on.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Ev_Candlelight",
        Name = "Red Flame",
        Category = "Event",
        Clue = "Candlelight event. Every flame burns gold. One turns red.",
        Tip = "Watch the flames.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Ev_ColdSnap",
        Name = "Warm Blooded",
        Category = "Event",
        Clue = "Cold Snap event. Everyone shivers. One doesn\'t feel the cold.",
        Tip = "Whose breath doesn\'t show?",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Follower",
        IndexHidden = true,
        Name = "The Ambush",
        Category = "Supernatural",
        Clue = "It sits perfectly still until it suddenly lunges.",
        Tip = "Be ready to shoot the moment it moves."
    }
}

local CodexById = {}
local CodexByNameLower = {}
for _, entry in ipairs(ANOMALY_DB) do
    if entry.Id then
        CodexById[entry.Id] = entry
    end
    if entry.Name then
        CodexByNameLower[string.lower(entry.Name)] = entry
    end
end

-- ============================================================================
-- 3. RUNTIME STATE & CLEANUP REGISTRY
-- ============================================================================
local State = {
    Unloaded = false,
    StartedAt = os.clock(),
    UIVisible = true,
    Minimized = false,
    ActiveTab = "Monitor",
    SearchQuery = "",
    CategoryFilter = "All",
    CurrentRunsCount = 0,
    PassengersScanned = 0,
    TemplateLoaded = false,
    ScanRootName = "Runs",
    LastRunEvent = "Waiting for Runs...",
    LastFireClock = 0,
    LastDedupeKey = "",
    LastDedupeClock = 0,
    MonitorRefreshPending = false,
}

local Session = {
    Hits = 0,
    Misses = 0,
    TotalCoinsParsed = 0,
    Discovered = {},
    WrongTargets = {},
    HintLogs = {},
}

local Connections = {}
local ActiveSignals = {}
local ActiveMarkers = {}
local NotifiedSignalKeys = {}

local InstanceIds = setmetatable({}, { __mode = "k" })
local NextInstanceUid = 0

local function getInstanceKey(prefix, inst)
    local uid = InstanceIds[inst]
    if not uid then
        NextInstanceUid += 1
        uid = NextInstanceUid
        InstanceIds[inst] = uid
    end
    return prefix .. ":" .. tostring(uid)
end

local function trackConnection(conn)
    if conn then
        table.insert(Connections, conn)
    end
    return conn
end

local function trim(str)
    return (tostring(str or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function extractAnimNumericId(animId)
    return string.match(tostring(animId or ""), "(%d+)")
end

local function countMap(tbl)
    local n = 0
    for _ in pairs(tbl) do
        n += 1
    end
    return n
end

local function countConfirmedSignals()
    local n = 0
    for _, sig in pairs(ActiveSignals) do
        if sig.Confirmed then
            n += 1
        end
    end
    return n
end

local function median(values)
    local n = #values
    if n == 0 then
        return nil
    end
    table.sort(values)
    if n % 2 == 1 then
        return values[(n + 1) / 2]
    else
        return (values[n / 2] + values[n / 2 + 1]) * 0.5
    end
end

local function cframeAngleDeg(cfA, cfB)
    local dotLook = math.clamp(cfA.LookVector:Dot(cfB.LookVector), -1, 1)
    local dotUp = math.clamp(cfA.UpVector:Dot(cfB.UpVector), -1, 1)
    local angLook = math.deg(math.acos(dotLook))
    local angUp = math.deg(math.acos(dotUp))
    return math.max(angLook, angUp)
end

local function isPlayerCharacter(inst)
    if not inst then
        return false
    end
    if inst:IsA("Model") and Players:GetPlayerFromCharacter(inst) ~= nil then
        return true
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        if char and (inst == char or inst:IsDescendantOf(char)) then
            return true
        end
    end
    return false
end

local function resolveWorldPosition(inst)
    if not inst or not inst.Parent then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst.Position
    elseif inst:IsA("Attachment") then
        return inst.WorldPosition
    elseif inst:IsA("Model") then
        local ok, cf = pcall(inst.GetPivot, inst)
        if ok and typeof(cf) == "CFrame" then
            return cf.Position
        end
        local part = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position or nil
    else
        local ancestorPart = inst:FindFirstAncestorWhichIsA("BasePart")
        if ancestorPart then
            return ancestorPart.Position
        end
        local ancestorModel = inst:FindFirstAncestorWhichIsA("Model")
        if ancestorModel then
            return resolveWorldPosition(ancestorModel)
        end
    end
    return nil
end

local function getDistanceToCamera(inst)
    local cam = Workspace.CurrentCamera
    local pos = resolveWorldPosition(inst)
    if cam and pos then
        return (pos - cam.CFrame.Position).Magnitude
    end
    return nil
end

-- ============================================================================
-- 4. HIGHLIGHT & BILLBOARD MARKER MANAGER (CONFIRMED ANOMALIES ONLY)
-- ============================================================================
local function clearMarker(target)
    local marker = ActiveMarkers[target]
    if not marker then
        return
    end
    if marker.Highlight and marker.Highlight.Parent then
        pcall(marker.Highlight.Destroy, marker.Highlight)
    end
    if marker.Billboard and marker.Billboard.Parent then
        pcall(marker.Billboard.Destroy, marker.Billboard)
    end
    ActiveMarkers[target] = nil
end

local function clearAllMarkers()
    for target in pairs(ActiveMarkers) do
        clearMarker(target)
    end
end

local function resolveMarkerAdornee(inst)
    if not inst or not inst.Parent then
        return nil, nil
    end
    if inst:IsA("Model") then
        local part = inst.PrimaryPart or inst:FindFirstChild("Head") or inst:FindFirstChildWhichIsA("BasePart", true)
        return inst, part
    elseif inst:IsA("BasePart") then
        return inst, inst
    elseif inst:IsA("Attachment") then
        local parentPart = inst.Parent and inst.Parent:IsA("BasePart") and inst.Parent or inst:FindFirstAncestorWhichIsA("BasePart")
        return parentPart, parentPart
    else
        local parentModel = inst:FindFirstAncestorWhichIsA("Model")
        if parentModel and not isPlayerCharacter(parentModel) then
            local part = parentModel.PrimaryPart or parentModel:FindFirstChildWhichIsA("BasePart", true)
            return parentModel, part
        end
        local parentPart = inst:FindFirstAncestorWhichIsA("BasePart")
        return parentPart, parentPart
    end
end

local function attachMarker(inst, labelText, color)
    local adornee, partForBillboard = resolveMarkerAdornee(inst)
    if not adornee or isPlayerCharacter(adornee) then
        return false
    end

    local existing = ActiveMarkers[adornee]
    if existing and existing.Highlight and existing.Highlight.Parent and existing.Label == labelText then
        return true
    end

    clearMarker(adornee)

    if countMap(ActiveMarkers) >= CONFIG.HighlightMaxActive then
        local oldestKey = next(ActiveMarkers)
        if oldestKey then
            clearMarker(oldestKey)
        end
    end

    local resolvedColor = color or CATEGORY_COLORS.Default

    local okHl, hl = pcall(function()
        local h = Instance.new("Highlight")
        h.Name = "FTA_Hub_Highlight"
        h.Adornee = adornee
        h.FillColor = resolvedColor
        h.OutlineColor = Color3.new(1, 1, 1)
        h.FillTransparency = 0.45
        h.OutlineTransparency = 0
        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        h.Parent = adornee
        return h
    end)
    if not okHl or not hl then
        return false
    end

    local bb = nil
    if partForBillboard then
        pcall(function()
            local b = Instance.new("BillboardGui")
            b.Name = "FTA_Hub_Billboard"
            b.Adornee = partForBillboard
            b.Size = UDim2.new(0, 220, 0, 28)
            b.StudsOffset = Vector3.new(0, 2.8, 0)
            b.AlwaysOnTop = true
            b.Parent = partForBillboard

            local txt = Instance.new("TextLabel")
            txt.Size = UDim2.fromScale(1, 1)
            txt.BackgroundColor3 = Color3.fromRGB(16, 19, 28)
            txt.BackgroundTransparency = 0.15
            txt.TextColor3 = resolvedColor
            txt.Font = Enum.Font.GothamBold
            txt.TextSize = 12
            txt.TextTruncate = Enum.TextTruncate.AtEnd
            txt.Text = " " .. tostring(labelText or adornee.Name) .. " "
            txt.Parent = b

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 6)
            corner.Parent = txt

            local stroke = Instance.new("UIStroke")
            stroke.Color = resolvedColor
            stroke.Thickness = 1
            stroke.Transparency = 0.35
            stroke.Parent = txt

            bb = b
        end)
    end

    ActiveMarkers[adornee] = {
        Highlight = hl,
        Billboard = bb,
        Color = resolvedColor,
        Label = labelText,
    }
    return true
end

-- ============================================================================
-- 5. HINT PAYLOAD PARSER & TELEMETRY
-- ============================================================================
local function lookupCodex(query)
    local q = trim(query)
    if q == "" then
        return nil
    end
    if CodexById[q] then
        return CodexById[q]
    end
    local lower = string.lower(q)
    if CodexByNameLower[lower] then
        return CodexByNameLower[lower]
    end
    for _, entry in ipairs(ANOMALY_DB) do
        if string.find(string.lower(entry.Name), lower, 1, true)
            or string.find(string.lower(entry.Id), lower, 1, true) then
            return entry
        end
    end
    return nil
end

local function parseHintPayload(message, duration)
    local msg = tostring(message or "")
    local normalized = string.gsub(msg, "\r\n", "\n")

    local anomalyName, rewardCoins = string.match(
        normalized,
        "NEW%s+ANOMALY%s+DISCOVERED%s*\n%s*(.-)%s+%+%s*(%d+)%s*coins?"
    )
    if anomalyName then
        local cleanName = trim(anomalyName)
        local codexEntry = lookupCodex(cleanName)
        return {
            Category = "HIT_DISCOVERY",
            AnomalyName = cleanName,
            CodexId = codexEntry and codexEntry.Id or nil,
            CodexCategory = codexEntry and codexEntry.Category or nil,
            RewardCoins = tonumber(rewardCoins) or 0,
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    if string.find(string.lower(msg), "missed%.%s*reloading") then
        return {
            Category = "MISS_RELOAD",
            Reason = "Missed / Reloading",
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    local wrongPlayer = string.match(msg, "^(.-)%s+picked%s+the%s+wrong%s+passenger")
    if wrongPlayer then
        return {
            Category = "MISS_WRONG_TARGET",
            TargetPlayer = trim(wrongPlayer),
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    return {
        Category = "OTHER",
        Duration = tonumber(duration) or 0,
        RawMessage = msg,
    }
end

local function parseHintPayloadSafe(message, duration)
    local ok, res = pcall(parseHintPayload, message, duration)
    if ok and type(res) == "table" then
        return res
    end
    return {
        Category = "OTHER",
        Duration = tonumber(duration) or 0,
        RawMessage = tostring(message or ""),
    }
end

local UI = {
    RefreshMonitor = function() end,
    RefreshCodex = function() end,
    RefreshTelemetry = function() end,
    SetStatus = function(_msg) end,
    ShowAlert = function(_msg) end,
}

local function scheduleMonitorRefresh()
    if State.Unloaded or State.MonitorRefreshPending then
        return
    end
    State.MonitorRefreshPending = true
    task.defer(function()
        State.MonitorRefreshPending = false
        if not State.Unloaded then
            pcall(UI.RefreshMonitor)
        end
    end)
end

local function recordHintParsed(parsed, sourceTag)
    local stamp = os.clock() - State.StartedAt
    if parsed.Category == "HIT_DISCOVERY" then
        Session.Hits += 1
        Session.TotalCoinsParsed += parsed.RewardCoins
        local key = parsed.CodexId or parsed.AnomalyName
        Session.Discovered[key] = (Session.Discovered[key] or 0) + 1
        pcall(UI.ShowAlert, string.format("DISCOVERED: %s (+%d coins)", parsed.AnomalyName, parsed.RewardCoins))
    elseif parsed.Category == "MISS_RELOAD" or parsed.Category == "MISS_WRONG_TARGET" then
        Session.Misses += 1
        if parsed.TargetPlayer then
            Session.WrongTargets[parsed.TargetPlayer] = (Session.WrongTargets[parsed.TargetPlayer] or 0) + 1
        end
    end

    table.insert(Session.HintLogs, 1, {
        Time = math.floor(stamp * 10) / 10,
        Source = sourceTag,
        Category = parsed.Category,
        RawMessage = parsed.RawMessage,
        CodexId = parsed.CodexId,
        RewardCoins = parsed.RewardCoins,
    })
    if #Session.HintLogs > 80 then
        table.remove(Session.HintLogs)
    end

    pcall(UI.RefreshCodex)
    pcall(UI.RefreshTelemetry)
end

-- ============================================================================
-- 6. LIVE SIGNAL REGISTRY (STRICT ANOMALY-ONLY GLOW)
-- ============================================================================
local function upsertSignal(key, record)
    if State.Unloaded then
        return
    end
    ActiveSignals[key] = record

    if record.Confirmed then
        if not NotifiedSignalKeys[key] then
            NotifiedSignalKeys[key] = true
            pcall(UI.ShowAlert, string.format("ANOMALY: %s (%s)", record.Title, record.Source))
        end
        if CONFIG.AutoHighlight and record.AutoGlow and record.Target and record.Target.Parent then
            attachMarker(record.Target, record.Label, record.Color)
        end
    elseif record.Target then
        local adornee = resolveMarkerAdornee(record.Target)
        if adornee then
            clearMarker(adornee)
        end
    end
    scheduleMonitorRefresh()
end

local function removeSignal(key)
    local existing = ActiveSignals[key]
    if existing then
        if existing.Target then
            local adornee = resolveMarkerAdornee(existing.Target)
            if adornee then
                clearMarker(adornee)
            end
        end
        ActiveSignals[key] = nil
        NotifiedSignalKeys[key] = nil
        scheduleMonitorRefresh()
    end
end

local function syncAllAutoHighlights()
    clearAllMarkers()
    if not CONFIG.AutoHighlight then
        return
    end
    for _, sig in pairs(ActiveSignals) do
        if sig.Confirmed and sig.AutoGlow and sig.Target and sig.Target.Parent then
            attachMarker(sig.Target, sig.Label, sig.Color)
        end
    end
end

local function resolveExplicitAnomalyId(inst)
    if not inst or isPlayerCharacter(inst) then
        return nil
    end

    local isAnomalyAttr = inst:GetAttribute("IsAnomaly")
    local anomalyAttr = inst:GetAttribute("Anomaly")
    local anomalyIdAttr = inst:GetAttribute("AnomalyId")

    if type(anomalyIdAttr) == "string" and anomalyIdAttr ~= "" then
        local lower = string.lower(trim(anomalyIdAttr))
        if lower ~= "none" and lower ~= "false" and lower ~= "normal" then
            local codex = lookupCodex(anomalyIdAttr)
            return codex and codex.Id or anomalyIdAttr
        end
    end

    if type(anomalyAttr) == "string" and anomalyAttr ~= "" then
        local lower = string.lower(trim(anomalyAttr))
        if lower ~= "none" and lower ~= "false" and lower ~= "normal" then
            local codex = lookupCodex(anomalyAttr)
            return codex and codex.Id or anomalyAttr
        end
    end

    if isAnomalyAttr == true or anomalyAttr == true then
        local codex = lookupCodex(inst.Name)
        return codex and codex.Id or inst.Name
    end

    for _, tag in ipairs(CollectionService:GetTags(inst)) do
        if CodexById[tag] then
            return tag
        elseif string.lower(tag) == "anomaly" then
            local codex = lookupCodex(inst.Name)
            return codex and codex.Id or "Anomaly"
        end
    end

    return nil
end

-- Sensor A: Notebook.NameWrite (from anomalyplay)
local BoundNotebooks = setmetatable({}, { __mode = "k" })

local function evaluateNotebook(notebook)
    local key = getInstanceKey("Notebook", notebook)
    if notebook.Parent and notebook:GetAttribute("NameWrite") then
        local codex = CodexById["NameNotebook"]
        upsertSignal(key, {
            Key = key,
            Confirmed = true,
            Source = "Runs.Notebook.NameWrite",
            CodexId = "NameNotebook",
            Title = codex and codex.Name or "Familiar Handwriting",
            Category = codex and codex.Category or "Supernatural",
            Detail = codex and codex.Tip or "Read what they're writing.",
            Label = "[NameNotebook] Familiar Handwriting",
            Color = CATEGORY_COLORS.Supernatural,
            Target = notebook,
            AutoGlow = true,
        })
    else
        removeSignal(key)
    end
end

local function bindNotebook(inst)
    if State.Unloaded or BoundNotebooks[inst] then
        return
    end
    if inst.Name == "Notebook" and inst:IsA("Model") then
        BoundNotebooks[inst] = true
        evaluateNotebook(inst)
        trackConnection(inst:GetAttributeChangedSignal("NameWrite"):Connect(function()
            evaluateNotebook(inst)
        end))
        trackConnection(inst.AncestryChanged:Connect(function(_, parent)
            if not parent then
                removeSignal(getInstanceKey("Notebook", inst))
            end
        end))
    end
end

-- Sensor B: CollectionService "LiveFeed" (from anomalyplay)
local function bindLiveFeedPart(inst)
    if State.Unloaded or not inst or not inst.Parent then
        return
    end
    local key = getInstanceKey("LiveFeed", inst)
    local codex = CodexById["LiveFeed"]
    upsertSignal(key, {
        Key = key,
        Confirmed = true,
        Source = "Tag:LiveFeed",
        CodexId = "LiveFeed",
        Title = codex and codex.Name or "Live Feed",
        Category = codex and codex.Category or "Supernatural",
        Detail = codex and codex.Tip or "Peek at the phones. Who's filming you?",
        Label = "[LiveFeed] Phone Screen",
        Color = CATEGORY_COLORS.Supernatural,
        Target = inst,
        AutoGlow = true,
    })
end

-- Sensor C: CollectionService "NearSound" (shared audio tag — NEVER auto-glows unless confirmed anomaly)
local BoundNearSounds = setmetatable({}, { __mode = "k" })

local function evaluateNearSound(sound)
    if State.Unloaded then
        return
    end
    local key = getInstanceKey("NearSound", sound)
    if not sound.Parent then
        removeSignal(key)
        return
    end

    local ancestorModel = sound:FindFirstAncestorWhichIsA("Model")
    local confirmedId = resolveExplicitAnomalyId(sound) or (ancestorModel and resolveExplicitAnomalyId(ancestorModel))

    if confirmedId then
        local codex = CodexById[confirmedId]
        local targetInst = ancestorModel or sound.Parent
        local cat = codex and codex.Category or "Supernatural"
        upsertSignal(key, {
            Key = key,
            Confirmed = true,
            Source = "NearSound+Anomaly",
            CodexId = codex and codex.Id or confirmedId,
            Title = codex and codex.Name or sound.Name,
            Category = cat,
            Detail = codex and codex.Tip or ("Sound: " .. sound.Name),
            Label = string.format("[%s] %s", codex and codex.Id or confirmedId, codex and codex.Name or sound.Name),
            Color = CATEGORY_COLORS[cat] or CATEGORY_COLORS.Default,
            Target = targetInst,
            AutoGlow = true,
        })
        return
    end

    upsertSignal(key, {
        Key = key,
        Confirmed = false,
        Source = "AudioOnly:NearSound",
        CodexId = nil,
        Title = "Audio: " .. sound.Name,
        Category = "Sensor",
        Detail = string.format("Playing: %s (Not confirmed anomaly)", tostring(sound.IsPlaying)),
        Label = "[Audio] " .. sound.Name,
        Color = CATEGORY_COLORS.Sensor,
        Target = sound.Parent,
        AutoGlow = false,
    })
end

local function bindNearSound(sound)
    if State.Unloaded or not sound:IsA("Sound") or BoundNearSounds[sound] then
        return
    end
    BoundNearSounds[sound] = true
    evaluateNearSound(sound)
    trackConnection(sound:GetPropertyChangedSignal("IsPlaying"):Connect(function()
        evaluateNearSound(sound)
    end))
    trackConnection(sound.AncestryChanged:Connect(function(_, parent)
        if not parent then
            removeSignal(getInstanceKey("NearSound", sound))
        end
    end))
end

-- Sensor D: NightmareDust (workspace.NightmareDust.ParticleEmitter)
local function scanNightmareDust(rigs)
    local dust = Workspace:FindFirstChild("NightmareDust")
    local key = "NightmareDust:Workspace"
    if not dust then
        removeSignal(key)
        return
    end

    local emitter = dust:FindFirstChildWhichIsA("ParticleEmitter", true)
    local isEnabled = true
    if emitter then
        isEnabled = emitter.Enabled
    end

    if not isEnabled then
        removeSignal(key)
        return
    end

    local dustPos = resolveWorldPosition(dust)
    local nearestRig, nearestDist = nil, 4.0
    if dustPos and rigs then
        for _, rig in ipairs(rigs) do
            local rp = resolveWorldPosition(rig)
            if rp then
                local d = (rp - dustPos).Magnitude
                if d < nearestDist then
                    nearestDist = d
                    nearestRig = rig
                end
            end
        end
    end

    local canGlowTarget = nil
    if nearestRig then
        canGlowTarget = nearestRig
    elseif dust:IsA("BasePart") and dust.Size.Magnitude <= 12 then
        canGlowTarget = dust
    end

    upsertSignal(key, {
        Key = key,
        Confirmed = true,
        Source = "Workspace.NightmareDust",
        CodexId = "StandDark",
        Title = nearestRig and "Nightmare Anomaly (Dust Target)" or "Nightmare Mode Active",
        Category = "Event",
        Detail = nearestRig
            and string.format("NightmareDust near passenger (%.1fm) — watch StandDark / DarkPose / GlowEyes", nearestDist)
            or "NightmareDust.ParticleEmitter enabled — check StandDark / DarkVisible / GlowEyes / DarkPose",
        Label = "[NIGHTMARE] Anomaly",
        Color = CATEGORY_COLORS.Event,
        Target = canGlowTarget or dust,
        AutoGlow = canGlowTarget ~= nil,
    })
end

-- ============================================================================
-- 7. PASSENGER TEMPLATE FINGERPRINT (ReplicatedStorage.Preload.Passenger.Passenger)
-- ============================================================================
local TemplateProfile = nil

local function getEffectivePartSize(part)
    local sz = part.Size
    local mesh = part:FindFirstChildWhichIsA("SpecialMesh")
    if mesh then
        return Vector3.new(sz.X * mesh.Scale.X, sz.Y * mesh.Scale.Y, sz.Z * mesh.Scale.Z)
    end
    return sz
end

local function buildTemplateProfile()
    if TemplateProfile then
        return TemplateProfile
    end
    local preload = ReplicatedStorage:FindFirstChild("Preload")
    local passengerFolder = preload and preload:FindFirstChild("Passenger")
    local templateModel = passengerFolder and passengerFolder:FindFirstChild("Passenger")
    if not templateModel or not templateModel:IsA("Model") then
        return nil
    end

    local partSet = {}
    local partSizes = {}
    local partTransparencies = {}
    local partCount = 0
    local motorDefaults = {}
    local hasFakeHead = false

    for _, d in ipairs(templateModel:GetDescendants()) do
        if d:IsA("BasePart") then
            partCount += 1
            partSet[d.Name] = true
            partSizes[d.Name] = getEffectivePartSize(d)
            partTransparencies[d.Name] = d.Transparency
            if d.Name == "FakeHead" then
                hasFakeHead = true
            end
        elseif d:IsA("Motor6D") then
            motorDefaults[d.Name] = { C0 = d.C0, C1 = d.C1 }
        end
    end

    TemplateProfile = {
        ModelName = templateModel.Name,
        PartSet = partSet,
        PartSizes = partSizes,
        PartTransparencies = partTransparencies,
        PartCount = partCount,
        MotorDefaults = motorDefaults,
        HasFakeHead = hasFakeHead,
    }
    State.TemplateLoaded = true
    return TemplateProfile
end

-- ============================================================================
-- 8. CAR-SCOPED PASSENGERS, ANIMATOR ACT_* & PROP CONSENSUS DETECTOR
-- ============================================================================
local function resolveScanContainer()
    local runs = Workspace:FindFirstChild("Runs")
    if runs and #runs:GetChildren() > 0 then
        return runs, "Runs"
    end
    for _, name in ipairs({ "Passengers", "NPCs", "CurrentRun", "Car", "Cars", "Train" }) do
        local folder = Workspace:FindFirstChild(name)
        if folder and #folder:GetChildren() > 0 then
            return folder, name
        end
    end
    return runs, "Runs"
end

local function isPassengerRig(model)
    if not model:IsA("Model") or isPlayerCharacter(model) then
        return false
    end

    if model.Parent and model.Parent.Name == "Passengers" then
        return true
    end

    if model:GetAttribute("Idle") ~= nil or model:GetAttribute("IdleAnim") ~= nil then
        return true
    end

    local tmpl = buildTemplateProfile()
    if tmpl then
        if model.Name == tmpl.ModelName then
            return true
        end
        local matchCount = 0
        for _, ch in ipairs(model:GetChildren()) do
            if ch:IsA("BasePart") and tmpl.PartSet[ch.Name] then
                matchCount += 1
                if matchCount >= 4 then
                    return true
                end
            end
        end
    end

    if model:FindFirstChildOfClass("Humanoid") ~= nil then
        return true
    end
    local head = model:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
        if torso and torso:IsA("BasePart") then
            return true
        end
    end
    return false
end

local MAIN_BODY_PART_NAMES = {
    ["Head"] = true,
    ["FakeHead"] = true,
    ["Torso"] = true,
    ["UpperTorso"] = true,
    ["LowerTorso"] = true,
    ["Left Arm"] = true,
    ["Right Arm"] = true,
    ["Left Leg"] = true,
    ["Right Leg"] = true,
    ["LeftUpperArm"] = true,
    ["LeftLowerArm"] = true,
    ["LeftHand"] = true,
    ["RightUpperArm"] = true,
    ["RightLowerArm"] = true,
    ["RightHand"] = true,
    ["LeftUpperLeg"] = true,
    ["LeftLowerLeg"] = true,
    ["LeftFoot"] = true,
    ["RightUpperLeg"] = true,
    ["RightLowerLeg"] = true,
    ["RightFoot"] = true,
}

local function measureSideLimbLength(model, sidePrefix)
    local total = 0
    local found = 0
    for _, ch in ipairs(model:GetChildren()) do
        if ch:IsA("BasePart") and string.sub(ch.Name, 1, #sidePrefix) == sidePrefix then
            if string.find(ch.Name, "Arm", 1, true) or string.find(ch.Name, "Hand", 1, true) then
                local s = getEffectivePartSize(ch)
                total += math.max(s.X, s.Y, s.Z)
                found += 1
            end
        end
    end
    return found > 0 and total or nil
end

local function measureSideLegLength(model, sidePrefix)
    local total = 0
    local found = 0
    for _, ch in ipairs(model:GetChildren()) do
        if ch:IsA("BasePart") and string.sub(ch.Name, 1, #sidePrefix) == sidePrefix then
            if string.find(ch.Name, "Leg", 1, true) or string.find(ch.Name, "Foot", 1, true) then
                local s = getEffectivePartSize(ch)
                total += math.max(s.X, s.Y, s.Z)
                found += 1
            end
        end
    end
    return found > 0 and total or nil
end

local function countArmParts(model)
    local n = 0
    for _, ch in ipairs(model:GetChildren()) do
        if ch:IsA("BasePart") and not ch:GetAttribute("Prop") and (string.find(ch.Name, "Arm", 1, true) or string.find(ch.Name, "Hand", 1, true)) then
            n += 1
        end
    end
    return n
end

local function countRigEffects(model)
    local emitters, lights = 0, 0
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("ParticleEmitter") and d.Enabled then
            emitters += 1
        elseif (d:IsA("PointLight") or d:IsA("SpotLight")) and d.Enabled then
            lights += 1
        end
    end
    return emitters, lights
end

local function mapMotor6DAnomaly(motorName, posDiff, _angleDeg)
    local low = string.lower(motorName)
    if string.find(low, "neck", 1, true) or string.find(low, "fakehead", 1, true) then
        if posDiff > 0.45 then
            return "LongNeck"
        end
        return "HeadTurn"
    elseif string.find(low, "shoulder", 1, true) then
        return "ArmBend"
    elseif string.find(low, "wrist", 1, true) then
        return "WristSpin"
    elseif string.find(low, "knee", 1, true) then
        return "BackKnees"
    elseif string.find(low, "hip", 1, true) then
        return "Folded"
    end
    if posDiff > 0.55 then
        return "LongNeck"
    end
    return "HeadTurn"
end

local function checkPlayingActAnimations(rig)
    local hum = rig:FindFirstChildOfClass("Humanoid")
    local animator = hum and hum:FindFirstChildOfClass("Animator")
    if not animator then
        return nil, nil
    end

    local okTracks, tracks = pcall(animator.GetPlayingAnimationTracks, animator)
    if not okTracks or type(tracks) ~= "table" then
        return nil, nil
    end

    for _, track in ipairs(tracks) do
        local anim = track.Animation
        local animName = anim and anim.Name or track.Name or ""
        local numId = anim and extractAnimNumericId(anim.AnimationId)

        if numId and ACT_ANIM_TO_CODEX[numId] then
            local info = ACT_ANIM_TO_CODEX[numId]
            return info.Id, string.format("Playing %s (id=%s)", info.Label, numId)
        end

        if string.sub(animName, 1, 4) == "Act_" then
            local guessedId = string.sub(animName, 5)
            local codex = lookupCodex(guessedId)
            return (codex and codex.Id or "HeadTurn"), string.format("Playing %s", animName)
        end

        -- Any unknown non-Idle_* animation loaded on passenger
        if numId and not NORMAL_IDLE_ANIM_IDS[numId] and track.WeightCurrent > 0.05 then
            if string.sub(animName, 1, 5) ~= "Idle_" then
                local codex = lookupCodex(animName)
                if codex then
                    return codex.Id, string.format("Playing %s (id=%s)", animName, numId)
                end
            end
        end
    end

    return nil, nil
end

local function checkPropAnomalies(rig, propModelsByName)
    local idleKind = rig:GetAttribute("Idle")
    -- Verified from Passenger module: Idle == "Watch" always welds a Prop named "Watch"
    if idleKind == "Watch" and not rig:FindFirstChild("Watch") then
        return "NoWatch", "Idle=Watch but Watch prop is missing"
    end

    -- Compare prop Weld.C0 orientation against same-prop peers in the same car
    for _, ch in ipairs(rig:GetChildren()) do
        if ch:GetAttribute("Prop") then
            local weld = ch:FindFirstChild("Weld")
            local peerWelds = propModelsByName[ch.Name]
            if weld and weld:IsA("Weld") and peerWelds and #peerWelds >= 2 then
                local matchCount = 0
                for _, otherWeld in ipairs(peerWelds) do
                    if cframeAngleDeg(weld.C0, otherWeld.C0) <= 45 then
                        matchCount += 1
                    end
                end
                -- If this prop is rotated > 45 deg away from every other matching prop in the car
                if matchCount == 1 and #peerWelds >= 3 then
                    local low = string.lower(ch.Name)
                    if low == "coffee" or low == "cocoa" then
                        return "UpsideCoffee", "Coffee/Cocoa prop orientation flipped"
                    elseif low == "paper" or low == "newspaper" then
                        return "UpsidePaper", "Newspaper prop orientation flipped"
                    elseif low == "phone" then
                        return "BackwardPhone", "Phone prop orientation flipped"
                    elseif low == "pen" then
                        return "ReversedPen", "Pen prop orientation flipped"
                    end
                end
            end
        end
    end

    return nil, nil
end

local function analyzePassengerGroup(rigs, seats, tmpl, seenRigKeys)
    local headYs, headXs, neckDists, armCounts, emitterCounts, lightCounts = {}, {}, {}, {}, {}, {}
    local rigProfiles = {}
    local seatDots = {}
    local seatOffsets = {}
    local motorC0X, motorC0Y, motorC0Z = {}, {}, {}
    local motorRotByIdle = {} -- [idleKind][mName] = { CFrame }
    local motorTfPos, motorTfSamples = {}, {}
    local weldC0X, weldC0Y, weldC0Z = {}, {}, {}
    local fakeHeadOffsetsX, fakeHeadOffsetsY, fakeHeadOffsetsZ = {}, {}, {}
    local fakeHeadCount = 0
    local partTransSamples = {}
    local propModelsByName = {} -- [propName] = { Weld }

    for _, rig in ipairs(rigs) do
        local head = rig:FindFirstChild("Head")
        local fakeHead = head and head:FindFirstChild("FakeHead")
        local visualHead = (fakeHead and fakeHead:IsA("BasePart") and fakeHead) or (head and head:IsA("BasePart") and head) or nil
        local torso = rig:FindFirstChild("UpperTorso") or rig:FindFirstChild("Torso")
        local root = rig:FindFirstChild("HumanoidRootPart") or torso
        local idleKind = tostring(rig:GetAttribute("Idle") or "")

        for _, ch in ipairs(rig:GetChildren()) do
            if ch:GetAttribute("Prop") then
                local w = ch:FindFirstChild("Weld")
                if w and w:IsA("Weld") then
                    propModelsByName[ch.Name] = propModelsByName[ch.Name] or {}
                    table.insert(propModelsByName[ch.Name], w)
                end
            end
        end

        if fakeHead and fakeHead:IsA("BasePart") then
            fakeHeadCount += 1
            if head and head:IsA("BasePart") then
                local rel = head.CFrame:PointToObjectSpace(fakeHead.Position)
                table.insert(fakeHeadOffsetsX, rel.X)
                table.insert(fakeHeadOffsetsY, rel.Y)
                table.insert(fakeHeadOffsetsZ, rel.Z)
            end
        end

        if visualHead then
            local hSize = getEffectivePartSize(visualHead)
            table.insert(headYs, hSize.Y)
            table.insert(headXs, math.max(hSize.X, hSize.Z))
            if torso and torso:IsA("BasePart") then
                table.insert(neckDists, (visualHead.Position - torso.Position).Magnitude)
            end
        end

        local armsN = countArmParts(rig)
        if armsN > 0 then
            table.insert(armCounts, armsN)
        end

        local emitN, lightN = countRigEffects(rig)
        table.insert(emitterCounts, emitN)
        table.insert(lightCounts, lightN)

        local motors, welds, partMap = {}, {}, {}
        for _, d in ipairs(rig:GetDescendants()) do
            if d:IsA("Motor6D") then
                motors[d.Name] = d
                motorC0X[d.Name] = motorC0X[d.Name] or {}
                motorC0Y[d.Name] = motorC0Y[d.Name] or {}
                motorC0Z[d.Name] = motorC0Z[d.Name] or {}
                table.insert(motorC0X[d.Name], d.C0.Position.X)
                table.insert(motorC0Y[d.Name], d.C0.Position.Y)
                table.insert(motorC0Z[d.Name], d.C0.Position.Z)

                if idleKind ~= "" then
                    motorRotByIdle[idleKind] = motorRotByIdle[idleKind] or {}
                    motorRotByIdle[idleKind][d.Name] = motorRotByIdle[idleKind][d.Name] or {}
                    table.insert(motorRotByIdle[idleKind][d.Name], d.C0)
                end

                motorTfPos[d.Name] = motorTfPos[d.Name] or {}
                table.insert(motorTfPos[d.Name], d.Transform.Position.Magnitude)
                motorTfSamples[d.Name] = motorTfSamples[d.Name] or {}
                table.insert(motorTfSamples[d.Name], d.Transform)
            elseif d:IsA("Weld") then
                local pModel = d:FindFirstAncestorOfClass("Model")
                local isPropWeld = (d.Parent and d.Parent:GetAttribute("Prop")) or (pModel and pModel:GetAttribute("Prop"))
                if not isPropWeld then
                    local wKey = (d.Parent and d.Parent.Name or "") .. "." .. d.Name
                    welds[wKey] = d
                    weldC0X[wKey] = weldC0X[wKey] or {}
                    weldC0Y[wKey] = weldC0Y[wKey] or {}
                    weldC0Z[wKey] = weldC0Z[wKey] or {}
                    table.insert(weldC0X[wKey], d.C0.Position.X)
                    table.insert(weldC0Y[wKey], d.C0.Position.Y)
                    table.insert(weldC0Z[wKey], d.C0.Position.Z)
                end
            elseif d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Accessory") and not d:GetAttribute("Prop") then
                partMap[d.Name] = d
                partTransSamples[d.Name] = partTransSamples[d.Name] or {}
                table.insert(partTransSamples[d.Name], d.Transparency)
            end
        end

        local nearestSeat, nearestDist = nil, 2.2
        if root and root:IsA("BasePart") then
            for _, s in ipairs(seats) do
                local dx = root.Position.X - s.Position.X
                local dz = root.Position.Z - s.Position.Z
                local xz = math.sqrt(dx * dx + dz * dz)
                local dy = root.Position.Y - s.Position.Y
                if xz < nearestDist and dy > -1.0 and dy < 4.0 then
                    nearestDist = xz
                    nearestSeat = s
                end
            end
        end

        local seatDot, seatDy = nil, nil
        if nearestSeat and torso and torso:IsA("BasePart") and root and root:IsA("BasePart") then
            seatDot = torso.CFrame.LookVector:Dot(nearestSeat.CFrame.LookVector)
            seatDy = root.Position.Y - nearestSeat.Position.Y
            table.insert(seatDots, seatDot)
            table.insert(seatOffsets, seatDy)
        end

        rigProfiles[rig] = {
            Head = head,
            FakeHead = (fakeHead and fakeHead:IsA("BasePart")) and fakeHead or nil,
            VisualHead = visualHead,
            Torso = torso,
            Root = root,
            IdleKind = idleKind,
            ArmsCount = armsN,
            Emitters = emitN,
            Lights = lightN,
            Motors = motors,
            Welds = welds,
            PartMap = partMap,
            NearestSeat = nearestSeat,
            SeatDot = seatDot,
            SeatDy = seatDy,
        }
    end

    local medHeadY = median(headYs)
    local medHeadX = median(headXs)
    local medNeck = median(neckDists)
    local medArms = median(armCounts)
    local medSeatDy = median(seatOffsets)
    local medEmitters = median(emitterCounts) or 0
    local medLights = median(lightCounts) or 0

    local medPartTrans = {}
    for pName, list in pairs(partTransSamples) do
        medPartTrans[pName] = median(list)
    end

    local medFakeHeadOffset = nil
    if #fakeHeadOffsetsX >= 3 then
        medFakeHeadOffset = Vector3.new(median(fakeHeadOffsetsX), median(fakeHeadOffsetsY), median(fakeHeadOffsetsZ))
    end

    local medMotorPos = {}
    for mName, xs in pairs(motorC0X) do
        if #xs >= 3 then
            medMotorPos[mName] = Vector3.new(median(xs), median(motorC0Y[mName]), median(motorC0Z[mName]))
        end
    end

    local medWeldPos = {}
    for wKey, xs in pairs(weldC0X) do
        if #xs >= 3 then
            medWeldPos[wKey] = Vector3.new(median(xs), median(weldC0Y[wKey]), median(weldC0Z[wKey]))
        end
    end

    local medMotorTfMag = {}
    for mName, mags in pairs(motorTfPos) do
        if #mags >= 3 then
            medMotorTfMag[mName] = median(mags)
        end
    end

    local consensusTf = {}
    for mName, list in pairs(motorTfSamples) do
        if #list >= 3 then
            local bestRef, bestMatches = nil, 0
            for i = 1, #list do
                local matches = 0
                for j = 1, #list do
                    if cframeAngleDeg(list[i], list[j]) <= 35 then
                        matches += 1
                    end
                end
                if matches > bestMatches then
                    bestMatches = matches
                    bestRef = list[i]
                end
            end
            if bestRef and bestMatches >= math.ceil(#list * 0.65) then
                consensusTf[mName] = bestRef
            end
        end
    end

    local posSeatCount, negSeatCount = 0, 0
    for _, d in ipairs(seatDots) do
        if d > 0.35 then
            posSeatCount += 1
        elseif d < -0.35 then
            negSeatCount += 1
        end
    end
    local majoritySeatSign = nil
    if #seatDots >= 3 then
        if posSeatCount >= negSeatCount * 2 and posSeatCount >= 2 then
            majoritySeatSign = 1
        elseif negSeatCount >= posSeatCount * 2 and negSeatCount >= 2 then
            majoritySeatSign = -1
        end
    end

    for _, rig in ipairs(rigs) do
        local prof = rigProfiles[rig]
        local detectedId = nil
        local detectedReason = nil

        -- 0. HIGHEST CONFIDENCE: Playing Act_* AnimationTrack on Animator
        detectedId, detectedReason = checkPlayingActAnimations(rig)

        -- 1. Prop checks (NoWatch + flipped prop Weld.C0)
        if not detectedId then
            detectedId, detectedReason = checkPropAnomalies(rig, propModelsByName)
        end

        -- 2. Rare Head.FakeHead
        if not detectedId and prof.FakeHead and #rigs >= 3 and fakeHeadCount <= math.max(1, math.floor(#rigs * 0.25)) then
            detectedId = "Smile"
            detectedReason = string.format("Rare Head.FakeHead (%d/%d in car)", fakeHeadCount, #rigs)
        end

        -- 3. Translucent body part check
        if not detectedId then
            for pName, part in pairs(prof.PartMap) do
                if MAIN_BODY_PART_NAMES[pName] or (tmpl and tmpl.PartSet[pName]) then
                    local baseTrans = medPartTrans[pName] or (tmpl and tmpl.PartTransparencies[pName]) or 0
                    if baseTrans < 0.1 and part.Transparency >= 0.18 and part.Transparency <= 0.85 then
                        detectedId = "Translucent"
                        detectedReason = string.format("%s Transparency=%.2f (med=%.2f)", pName, part.Transparency, baseTrans)
                        break
                    end
                end
            end
        end

        -- 4. FakeHead relative offset outlier
        if not detectedId and prof.FakeHead and prof.Head and prof.Head:IsA("BasePart") and medFakeHeadOffset then
            local rel = prof.Head.CFrame:PointToObjectSpace(prof.FakeHead.Position)
            local diff = (rel - medFakeHeadOffset).Magnitude
            if diff > 0.35 then
                detectedId = "FaceSlide"
                detectedReason = string.format("FakeHead offset=%.2f from Head", diff)
            end
        end

        -- 5. ThirdArm check
        if not detectedId and medArms and #rigs >= 3 and prof.ArmsCount >= (medArms + 1) then
            detectedId = "ThirdArm"
            detectedReason = string.format("Arm parts=%d (car median=%d)", prof.ArmsCount, medArms)
        end

        -- 6. Asymmetric arm/leg length
        if not detectedId then
            local lArm = measureSideLimbLength(rig, "Left")
            local rArm = measureSideLimbLength(rig, "Right")
            local lLeg = measureSideLegLength(rig, "Left")
            local rLeg = measureSideLegLength(rig, "Right")
            if lArm and rArm and math.abs(lArm - rArm) > 0.5 then
                if lLeg and rLeg and math.abs(lLeg - rLeg) > 0.5 then
                    detectedId = "LongLimbs"
                    detectedReason = "Asymmetric arm & leg length"
                else
                    detectedId = "LongArm"
                    detectedReason = string.format("Arm diff=%.2f", math.abs(lArm - rArm))
                end
            end
        end

        -- 7. VisualHead size outliers (TallHead / BalloonHead)
        if not detectedId and prof.VisualHead then
            local tmplHeadSize = tmpl and (tmpl.PartSizes.FakeHead or tmpl.PartSizes.Head)
            local refY = medHeadY or (tmplHeadSize and tmplHeadSize.Y)
            local refX = medHeadX or (tmplHeadSize and math.max(tmplHeadSize.X, tmplHeadSize.Z))
            if (#rigs >= 3 or tmpl) and refY and refX then
                local hSize = getEffectivePartSize(prof.VisualHead)
                if hSize.Y > refY * 1.38 and math.max(hSize.X, hSize.Z) <= refX * 1.25 then
                    detectedId = "TallHead"
                    detectedReason = string.format("Head Y=%.2f (ref=%.2f)", hSize.Y, refY)
                elseif math.max(hSize.X, hSize.Z) > refX * 1.38 then
                    detectedId = "BalloonHead"
                    detectedReason = string.format("Head W=%.2f (ref=%.2f)", math.max(hSize.X, hSize.Z), refX)
                end
            end
        end

        -- 8. Motor6D C0.Position (global — normal Idle poses never alter C0.Position!) + Transform
        if not detectedId then
            for mName, motor in pairs(prof.Motors) do
                local refPos = medMotorPos[mName]
                local tmplMotor = tmpl and tmpl.MotorDefaults[mName]
                local posDiff = 0
                if refPos then
                    posDiff = (motor.C0.Position - refPos).Magnitude
                elseif tmplMotor then
                    posDiff = (motor.C0.Position - tmplMotor.C0.Position).Magnitude
                end
                if posDiff > 0.4 then
                    detectedId = mapMotor6DAnomaly(mName, posDiff, 0)
                    detectedReason = string.format("Motor %s C0.Pos offset=%.2f", mName, posDiff)
                    break
                end

                local tfDiffPos = medMotorTfMag[mName] and math.abs(motor.Transform.Position.Magnitude - medMotorTfMag[mName]) or 0
                local tfRef = consensusTf[mName]
                local tfDiffAng = tfRef and cframeAngleDeg(motor.Transform, tfRef) or 0
                if tfDiffPos > 0.55 or tfDiffAng > 95 then
                    detectedId = mapMotor6DAnomaly(mName, tfDiffPos, tfDiffAng)
                    detectedReason = string.format("Motor %s pose offset=%.2f ang=%.0f°", mName, tfDiffPos, tfDiffAng)
                    break
                end
            end
        end

        if not detectedId then
            for wKey, weld in pairs(prof.Welds) do
                local refPos = medWeldPos[wKey]
                if refPos then
                    local posDiff = (weld.C0.Position - refPos).Magnitude
                    if posDiff > 0.4 then
                        detectedId = mapMotor6DAnomaly(wKey, posDiff, 0)
                        detectedReason = string.format("Weld %s C0 offset=%.2f", wKey, posDiff)
                        break
                    end
                end
            end
        end

        -- 9. LongNeck (VisualHead-Torso distance outlier)
        if not detectedId and #rigs >= 3 and prof.VisualHead and prof.Torso and medNeck then
            local neckDist = (prof.VisualHead.Position - prof.Torso.Position).Magnitude
            if neckDist > medNeck + 0.7 then
                detectedId = "LongNeck"
                detectedReason = string.format("Neck gap=%.2f (med=%.2f)", neckDist, medNeck)
            end
        end

        -- 10. Extreme HeadTurn / CeilingBend on VisualHead
        if not detectedId and prof.VisualHead and prof.Torso and prof.Torso.CFrame.UpVector.Y > 0.65 then
            local hLook = prof.VisualHead.CFrame.LookVector
            local tLook = prof.Torso.CFrame.LookVector
            local dot = hLook:Dot(tLook)
            if hLook.Y > 0.88 then
                detectedId = "CeilingBend"
                detectedReason = string.format("Head pitch up=%.2f", hLook.Y)
            elseif dot < -0.35 then
                detectedId = "HeadTurn"
                detectedReason = string.format("Head twisted backwards (dot=%.2f)", dot)
            end
        end

        -- 11. Backwards on seat
        if not detectedId and majoritySeatSign and prof.SeatDot then
            if (majoritySeatSign == 1 and prof.SeatDot < -0.45)
                or (majoritySeatSign == -1 and prof.SeatDot > 0.45) then
                detectedId = "Backwards"
                detectedReason = "Facing opposite to seat majority"
            end
        end

        -- 12. Hover above seat
        if not detectedId and #seatOffsets >= 3 and prof.SeatDy and medSeatDy then
            if prof.SeatDy > medSeatDy + 0.85 then
                detectedId = "Hover"
                detectedReason = string.format("Floating +%.2fm above seat", prof.SeatDy - medSeatDy)
            end
        end

        -- 13. ParticleEmitter / Light outlier
        if not detectedId and #rigs >= 3 and medEmitters == 0 and prof.Emitters > 0 then
            detectedId = "SoulLeak"
            detectedReason = string.format("Unexpected ParticleEmitter (%d)", prof.Emitters)
        elseif not detectedId and #rigs >= 3 and medLights == 0 and prof.Lights > 0 then
            detectedId = "GlowEyes"
            detectedReason = string.format("Unexpected Light (%d)", prof.Lights)
        end

        if detectedId then
            local key = getInstanceKey("RigOutlier", rig)
            seenRigKeys[key] = true
            local codex = CodexById[detectedId]
            local title = codex and codex.Name or detectedId
            local cat = codex and codex.Category or "Distorted Limb"
            upsertSignal(key, {
                Key = key,
                Confirmed = true,
                Source = "RigScan:" .. detectedId,
                CodexId = detectedId,
                Title = title,
                Category = cat,
                Detail = detectedReason or (codex and codex.Tip or ""),
                Label = string.format("[%s] %s", detectedId, title),
                Color = CATEGORY_COLORS[cat] or CATEGORY_COLORS.Default,
                Target = rig,
                AutoGlow = true,
            })
        end
    end
end

local function scanRunsForAnomalies()
    if State.Unloaded then
        return
    end

    local tmpl = buildTemplateProfile()
    local scanContainer, containerName = resolveScanContainer()
    State.ScanRootName = containerName
    State.CurrentRunsCount = scanContainer and #scanContainer:GetChildren() or 0

    local seenRigKeys = {}
    local allRigs = {}
    local groupsByCar = {}

    local function getCarGroup(inst)
        local passFolder = inst.Parent
        local carRoot = (passFolder and passFolder.Name == "Passengers" and passFolder.Parent) or scanContainer or Workspace
        if not groupsByCar[carRoot] then
            groupsByCar[carRoot] = { Rigs = {}, Seats = {} }
        end
        return groupsByCar[carRoot]
    end

    if scanContainer then
        for _, desc in ipairs(scanContainer:GetDescendants()) do
            if desc:IsA("Model") then
                if desc.Name == "Notebook" then
                    bindNotebook(desc)
                end

                local explicitId = resolveExplicitAnomalyId(desc)
                if explicitId then
                    local key = getInstanceKey("ModelAttr", desc)
                    seenRigKeys[key] = true
                    local codex = CodexById[explicitId]
                    local title = codex and codex.Name or desc.Name
                    local cat = codex and codex.Category or "Supernatural"
                    upsertSignal(key, {
                        Key = key,
                        Confirmed = true,
                        Source = "Attribute/Tag",
                        CodexId = codex and codex.Id or nil,
                        Title = title,
                        Category = cat,
                        Detail = codex and codex.Tip or ("Model: " .. desc.Name),
                        Label = string.format("[%s] %s", codex and codex.Id or "Anomaly", title),
                        Color = CATEGORY_COLORS[cat] or CATEGORY_COLORS.Default,
                        Target = desc,
                        AutoGlow = true,
                    })
                end

                if isPassengerRig(desc) then
                    table.insert(allRigs, desc)
                    table.insert(getCarGroup(desc).Rigs, desc)
                end
            elseif desc:IsA("Seat") or desc:IsA("VehicleSeat") then
                local carCursor = desc.Parent
                local assigned = false
                while carCursor and carCursor ~= scanContainer do
                    if carCursor:FindFirstChild("Passengers") then
                        groupsByCar[carCursor] = groupsByCar[carCursor] or { Rigs = {}, Seats = {} }
                        table.insert(groupsByCar[carCursor].Seats, desc)
                        assigned = true
                        break
                    end
                    carCursor = carCursor.Parent
                end
                if not assigned then
                    groupsByCar[scanContainer] = groupsByCar[scanContainer] or { Rigs = {}, Seats = {} }
                    table.insert(groupsByCar[scanContainer].Seats, desc)
                end
            end
        end
    end

    if #allRigs == 0 then
        for _, child in ipairs(Workspace:GetChildren()) do
            if child:IsA("Model") and isPassengerRig(child) then
                table.insert(allRigs, child)
                groupsByCar[Workspace] = groupsByCar[Workspace] or { Rigs = {}, Seats = {} }
                table.insert(groupsByCar[Workspace].Rigs, child)
            elseif child:IsA("Seat") or child:IsA("VehicleSeat") then
                groupsByCar[Workspace] = groupsByCar[Workspace] or { Rigs = {}, Seats = {} }
                table.insert(groupsByCar[Workspace].Seats, child)
            end
        end
    end

    State.PassengersScanned = #allRigs

    pcall(scanNightmareDust, allRigs)

    if CONFIG.EnableRigOutlierChecks and #allRigs > 0 then
        for _, group in pairs(groupsByCar) do
            if #group.Rigs > 0 then
                analyzePassengerGroup(group.Rigs, group.Seats, tmpl, seenRigKeys)
            end
        end
    end

    for key, sig in pairs(ActiveSignals) do
        if (string.sub(key, 1, 10) == "ModelAttr:" or string.sub(key, 1, 11) == "RigOutlier:") and not seenRigKeys[key] then
            removeSignal(key)
        elseif not sig.Target or not sig.Target.Parent then
            removeSignal(key)
        end
    end
end

local function rescanWorld()
    for _, inst in ipairs(CollectionService:GetTagged("LiveFeed")) do
        bindLiveFeedPart(inst)
    end
    for _, inst in ipairs(CollectionService:GetTagged("NearSound")) do
        bindNearSound(inst)
    end
    pcall(scanRunsForAnomalies)
    syncAllAutoHighlights()
    scheduleMonitorRefresh()
    return {
        RunsCount = State.CurrentRunsCount,
        PassengersScanned = State.PassengersScanned,
        TemplateLoaded = State.TemplateLoaded,
        ConfirmedSignals = countConfirmedSignals(),
        MarkersCount = countMap(ActiveMarkers),
    }
end

-- ============================================================================
-- 9. HOOK WORKSPACE.RUNS, COLLECTIONSERVICE & REMOTES.HINT
-- ============================================================================
local function initSensors()
    buildTemplateProfile()

    for _, inst in ipairs(CollectionService:GetTagged("LiveFeed")) do
        bindLiveFeedPart(inst)
    end
    trackConnection(CollectionService:GetInstanceAddedSignal("LiveFeed"):Connect(bindLiveFeedPart))
    trackConnection(CollectionService:GetInstanceRemovedSignal("LiveFeed"):Connect(function(inst)
        removeSignal(getInstanceKey("LiveFeed", inst))
    end))

    for _, inst in ipairs(CollectionService:GetTagged("NearSound")) do
        bindNearSound(inst)
    end
    trackConnection(CollectionService:GetInstanceAddedSignal("NearSound"):Connect(bindNearSound))
    trackConnection(CollectionService:GetInstanceRemovedSignal("NearSound"):Connect(function(inst)
        removeSignal(getInstanceKey("NearSound", inst))
    end))

    trackConnection(Workspace.ChildAdded:Connect(function(ch)
        if ch.Name == "NightmareDust" then
            task.defer(rescanWorld)
        end
    end))
    trackConnection(Workspace.ChildRemoved:Connect(function(ch)
        if ch.Name == "NightmareDust" then
            removeSignal("NightmareDust:Workspace")
        end
    end))

    task.spawn(function()
        local runs = Workspace:FindFirstChild("Runs") or Workspace:WaitForChild("Runs", CONFIG.WaitTimeout)
        if State.Unloaded then
            return
        end
        if not runs then
            State.LastRunEvent = "Runs not found (using fallback)"
            rescanWorld()
            trackConnection(Workspace.ChildAdded:Connect(function(ch)
                if ch.Name == "Runs" then
                    State.LastRunEvent = "workspace.Runs detected"
                    task.delay(0.25, rescanWorld)
                end
            end))
            return
        end

        State.CurrentRunsCount = #runs:GetChildren()
        State.LastRunEvent = string.format("Connected to Runs (%d active)", State.CurrentRunsCount)

        trackConnection(runs.DescendantAdded:Connect(function(desc)
            if desc.Name == "Notebook" and desc:IsA("Model") then
                bindNotebook(desc)
            end
        end))

        trackConnection(runs.ChildAdded:Connect(function(child)
            State.CurrentRunsCount = #runs:GetChildren()
            State.LastRunEvent = "Run entered: " .. child.Name
            task.delay(0.4, function()
                if not State.Unloaded then
                    rescanWorld()
                end
            end)
        end))

        trackConnection(runs.ChildRemoved:Connect(function(child)
            State.CurrentRunsCount = #runs:GetChildren()
            State.LastRunEvent = "Run cleared: " .. child.Name
            rescanWorld()
        end))

        rescanWorld()
    end)

    task.spawn(function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", CONFIG.WaitTimeout)
        local hint = remotes and (remotes:FindFirstChild("Hint") or remotes:WaitForChild("Hint", CONFIG.WaitTimeout))
        if State.Unloaded or not hint or not hint:IsA("RemoteEvent") then
            return
        end

        trackConnection(hint.OnClientEvent:Connect(function(message, duration)
            local dedupeKey = tostring(message) .. "|" .. tostring(duration)
            local now = os.clock()
            if dedupeKey == State.LastDedupeKey and (now - State.LastDedupeClock) < CONFIG.DedupeWindow then
                return
            end
            State.LastDedupeKey = dedupeKey
            State.LastDedupeClock = now

            local parsed = parseHintPayloadSafe(message, duration)
            recordHintParsed(parsed, "LiveServerEvent")
        end))
    end)
end

-- ============================================================================
-- 10. LOCAL TEST HELPERS, DIAGNOSTIC DUMP & EXPORT
-- ============================================================================
local function replayLocalHint(presetKey)
    if (os.clock() - State.LastFireClock) < CONFIG.ReplayCooldown then
        return false, "Cooldown active"
    end
    State.LastFireClock = os.clock()

    local presets = {
        Hit = { "NEW ANOMALY DISCOVERED\nThe Twitcher   +25 coins", 4 },
        Miss = { "Missed. Reloading...", 2.5 },
        Wrong = { (LocalPlayer and LocalPlayer.Name or "Player") .. " picked the wrong passenger.", 3 },
    }
    local p = presets[presetKey]
    if not p then
        return false, "Unknown preset"
    end

    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local hint = remotes and remotes:FindFirstChild("Hint")
    if not hint or not hint:IsA("RemoteEvent") then
        return false, "Remotes.Hint not found"
    end

    local fired = false
    if type(firesignal) == "function" then
        fired = pcall(firesignal, hint.OnClientEvent, p[1], p[2])
    end
    if not fired and type(getconnections) == "function" then
        local ok, conns = pcall(getconnections, hint.OnClientEvent)
        if ok and type(conns) == "table" then
            for _, conn in ipairs(conns) do
                if type(conn.Function) == "function" then
                    pcall(conn.Function, p[1], p[2])
                    fired = true
                end
            end
        end
    end

    return fired, fired and "Local hint dispatched" or "Executor lacks firesignal/getconnections"
end

local function formatAttrsAndTags(inst)
    local attrs = {}
    for k, v in pairs(inst:GetAttributes()) do
        table.insert(attrs, k .. "=" .. tostring(v))
    end
    local tags = CollectionService:GetTags(inst)
    local parts = {}
    if #attrs > 0 then
        table.insert(parts, "Attrs={" .. table.concat(attrs, ", ") .. "}")
    end
    if #tags > 0 then
        table.insert(parts, "Tags={" .. table.concat(tags, ", ") .. "}")
    end
    return #parts > 0 and (" [" .. table.concat(parts, " | ") .. "]") or ""
end

local function appendTreeLines(lines, root, depth, maxDepth, limit)
    if #lines >= limit or depth > maxDepth then
        return
    end
    local indent = string.rep("  ", depth)
    for _, ch in ipairs(root:GetChildren()) do
        if #lines >= limit then
            table.insert(lines, indent .. "... (truncated)")
            return
        end
        local extra = ""
        if ch:IsA("Model") or ch:IsA("Folder") or ch:IsA("Sound") or ch:IsA("Humanoid") or ch:IsA("Motor6D") or ch:IsA("ParticleEmitter") or ch:IsA("Weld") then
            extra = formatAttrsAndTags(ch)
        end
        table.insert(lines, string.format("%s- %s (%s)%s", indent, ch.Name, ch.ClassName, extra))
        if depth < maxDepth and (#ch:GetChildren() > 0) then
            if ch:IsA("Folder") or ch:IsA("Model") or ch:IsA("BasePart") then
                appendTreeLines(lines, ch, depth + 1, maxDepth, limit)
            end
        end
    end
end

local function dumpRunsDebug()
    local lines = {}
    table.insert(lines, "PlaceId: " .. tostring(game.PlaceId))

    local preload = ReplicatedStorage:FindFirstChild("Preload")
    local passFolder = preload and preload:FindFirstChild("Passenger")
    local passTmpl = passFolder and passFolder:FindFirstChild("Passenger")
    table.insert(lines, "=== Preload.Passenger.Passenger ===")
    if passTmpl then
        appendTreeLines(lines, passTmpl, 0, 3, 90)
    else
        table.insert(lines, "(Not found)")
    end

    table.insert(lines, "")
    table.insert(lines, "=== Workspace Top-Level ===")
    for _, ch in ipairs(Workspace:GetChildren()) do
        table.insert(lines, string.format("- %s (%s) [%d children]%s", ch.Name, ch.ClassName, #ch:GetChildren(), formatAttrsAndTags(ch)))
    end

    local runs = Workspace:FindFirstChild("Runs")
    table.insert(lines, "")
    table.insert(lines, "=== workspace.Runs Tree (max depth 5) ===")
    if runs then
        appendTreeLines(lines, runs, 0, 5, 320)
    else
        table.insert(lines, "(workspace.Runs not found)")
    end

    table.insert(lines, "")
    table.insert(lines, "=== ReplicatedStorage Remotes & Modules ===")
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if #lines >= 400 then
            break
        end
        if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("ModuleScript") then
            table.insert(lines, "- " .. d:GetFullName() .. " (" .. d.ClassName .. ")")
        end
    end

    local dumpText = table.concat(lines, "\n")
    local msgs = {}
    if type(setclipboard) == "function" then
        local okClip = pcall(setclipboard, dumpText)
        if okClip then
            table.insert(msgs, "Copied debug to clipboard")
        end
    end
    if type(writefile) == "function" then
        local okFile = pcall(writefile, CONFIG.DebugFile, dumpText)
        if okFile then
            table.insert(msgs, "Saved " .. CONFIG.DebugFile)
        end
    end
    if #msgs == 0 then
        print(dumpText)
        return true, "Printed debug to F9 Console"
    end
    return true, table.concat(msgs, " & ")
end

local function exportTelemetryJSON()
    if type(writefile) ~= "function" then
        return false, "Executor does not support writefile()"
    end
    local signalsDump = {}
    for _, sig in pairs(ActiveSignals) do
        table.insert(signalsDump, {
            Confirmed = sig.Confirmed,
            Source = sig.Source,
            CodexId = sig.CodexId,
            Title = sig.Title,
            Category = sig.Category,
            TargetPath = sig.Target and sig.Target:GetFullName() or "Destroyed",
        })
    end
    local payload = {
        PlaceId = game.PlaceId,
        ExportedAtUnix = os.time(),
        Stats = {
            Hits = Session.Hits,
            Misses = Session.Misses,
            TotalCoinsParsed = Session.TotalCoinsParsed,
            DiscoveredCount = countMap(Session.Discovered),
            TotalCodexEntries = #ANOMALY_DB,
        },
        Discovered = Session.Discovered,
        WrongTargets = Session.WrongTargets,
        ActiveSignals = signalsDump,
        HintLogs = Session.HintLogs,
    }
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
    if not ok then
        return false, "JSONEncode failed"
    end
    local wrote, err = pcall(writefile, CONFIG.OutputFile, encoded)
    if not wrote then
        return false, tostring(err)
    end
    return true, "Saved to " .. CONFIG.OutputFile
end

-- ============================================================================
-- 11. USER INTERFACE (SAFE PARENTING + ALERT BANNER + DARK SUITE)
-- ============================================================================
local function mountScreenGui(gui)
    local candidates = {}
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" then
            table.insert(candidates, hui)
        end
    end
    table.insert(candidates, CoreGui)

    local lp = LocalPlayer or Players.LocalPlayer
    if lp then
        local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
        if pg then
            table.insert(candidates, pg)
        end
    end

    for _, parentCandidate in ipairs(candidates) do
        pcall(function()
            local old = parentCandidate:FindFirstChild("FTA_Hub_Gui")
            if old then
                old:Destroy()
            end
        end)
        local ok = pcall(function()
            gui.Parent = parentCandidate
        end)
        if ok and gui.Parent == parentCandidate then
            return parentCandidate
        end
    end
    return nil
end

local function addCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    c.Parent = parent
    return c
end

local function addStroke(parent, color, thickness, transparency)
    local s = Instance.new("UIStroke")
    s.Color = color or Color3.fromRGB(55, 65, 90)
    s.Thickness = thickness or 1
    s.Transparency = transparency or 0
    s.Parent = parent
    return s
end

local function addScrollPadding(parent)
    local pad = Instance.new("UIPadding")
    pad.PaddingTop = UDim.new(0, 6)
    pad.PaddingBottom = UDim.new(0, 6)
    pad.PaddingLeft = UDim.new(0, 6)
    pad.PaddingRight = UDim.new(0, 10)
    pad.Parent = parent
    return pad
end

local function buildUI()
    local gui = Instance.new("ScreenGui")
    gui.Name = "FTA_Hub_Gui"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local mountedParent = mountScreenGui(gui)
    if not mountedParent then
        warn("[FTA Hub] Could not mount ScreenGui to gethui, CoreGui, or PlayerGui.")
        return
    end

    local alertBanner = Instance.new("TextLabel")
    alertBanner.Name = "AlertBanner"
    alertBanner.Size = UDim2.new(0, 420, 0, 32)
    alertBanner.Position = UDim2.new(0.5, -210, 0, 14)
    alertBanner.BackgroundColor3 = Color3.fromRGB(32, 18, 28)
    alertBanner.BackgroundTransparency = 0.08
    alertBanner.Font = Enum.Font.GothamBold
    alertBanner.TextSize = 13
    alertBanner.TextColor3 = Color3.fromRGB(255, 130, 115)
    alertBanner.Visible = false
    alertBanner.Parent = gui
    addCorner(alertBanner, 8)
    addStroke(alertBanner, Color3.fromRGB(255, 108, 92), 1.4, 0.15)

    local alertToken = 0
    function UI.ShowAlert(msg)
        if State.Unloaded then
            return
        end
        alertToken += 1
        local tok = alertToken
        alertBanner.Text = "  " .. tostring(msg) .. "  "
        alertBanner.Visible = true
        task.delay(5, function()
            if not State.Unloaded and alertToken == tok then
                alertBanner.Visible = false
            end
        end)
    end

    local main = Instance.new("Frame")
    main.Name = "MainFrame"
    main.Size = UDim2.new(0, 480, 0, 380)
    main.Position = UDim2.new(0.5, -240, 0.5, -190)
    main.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
    main.BorderSizePixel = 0
    main.ClipsDescendants = true
    main.Parent = gui
    addCorner(main, 10)
    addStroke(main, Color3.fromRGB(64, 130, 220), 1.2, 0.25)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 38)
    header.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    header.BorderSizePixel = 0
    header.Parent = main

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(1, -96, 1, 0)
    titleLabel.Position = UDim2.new(0, 12, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextSize = 13
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.TextColor3 = Color3.fromRGB(235, 242, 255)
    titleLabel.Text = "FTA Suite  •  Confirmed Anomaly Radar"
    titleLabel.Parent = header

    local function makeHeaderBtn(text, xOffset, bgColor)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 26, 0, 24)
        b.Position = UDim2.new(1, xOffset, 0.5, -12)
        b.BackgroundColor3 = bgColor
        b.Font = Enum.Font.GothamBold
        b.TextSize = 12
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = header
        addCorner(b, 6)
        return b
    end

    local minBtn = makeHeaderBtn("-", -64, Color3.fromRGB(48, 56, 76))
    local hideBtn = makeHeaderBtn("X", -34, Color3.fromRGB(165, 62, 68))

    local dragging, dragStart, startPos = false, nil, nil
    trackConnection(header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
        end
    end))
    trackConnection(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
    trackConnection(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))

    local body = Instance.new("Frame")
    body.Size = UDim2.new(1, 0, 1, -38)
    body.Position = UDim2.new(0, 0, 0, 38)
    body.BackgroundTransparency = 1
    body.Parent = main

    local tabBar = Instance.new("Frame")
    tabBar.Size = UDim2.new(1, -20, 0, 30)
    tabBar.Position = UDim2.new(0, 10, 0, 8)
    tabBar.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    tabBar.BorderSizePixel = 0
    tabBar.Parent = body
    addCorner(tabBar, 7)

    local tabLayout = Instance.new("UIListLayout")
    tabLayout.FillDirection = Enum.FillDirection.Horizontal
    tabLayout.Padding = UDim.new(0, 4)
    tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    tabLayout.Parent = tabBar

    local tabButtons = {}
    local tabPages = {}

    local contentArea = Instance.new("Frame")
    contentArea.Size = UDim2.new(1, -20, 1, -48)
    contentArea.Position = UDim2.new(0, 10, 0, 44)
    contentArea.BackgroundTransparency = 1
    contentArea.Parent = body

    local function switchTab(tabName)
        State.ActiveTab = tabName
        for name, btn in pairs(tabButtons) do
            local active = (name == tabName)
            btn.BackgroundColor3 = active and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(30, 35, 50)
            btn.TextColor3 = active and Color3.new(1, 1, 1) or Color3.fromRGB(175, 188, 214)
        end
        for name, page in pairs(tabPages) do
            page.Visible = (name == tabName)
        end
    end

    local function createTab(name, label)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0.325, 0, 0, 24)
        btn.BackgroundColor3 = Color3.fromRGB(30, 35, 50)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 11
        btn.TextColor3 = Color3.fromRGB(175, 188, 214)
        btn.Text = label
        btn.Parent = tabBar
        addCorner(btn, 5)
        tabButtons[name] = btn

        local page = Instance.new("Frame")
        page.Size = UDim2.fromScale(1, 1)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.Parent = contentArea
        tabPages[name] = page

        btn.MouseButton1Click:Connect(function()
            switchTab(name)
        end)
        return page
    end

    local monitorPage = createTab("Monitor", "Live Monitor (0)")
    local codexPage = createTab("Codex", "Codex (83)")
    local telemetryPage = createTab("Telemetry", "Telemetry & Tools")

    -- ========================================================================
    -- TAB 1: LIVE MONITOR
    -- ========================================================================
    local monTop = Instance.new("Frame")
    monTop.Size = UDim2.new(1, 0, 0, 56)
    monTop.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    monTop.Parent = monitorPage
    addCorner(monTop, 7)

    local monStatus = Instance.new("TextLabel")
    monStatus.Size = UDim2.new(1, -16, 0, 20)
    monStatus.Position = UDim2.new(0, 8, 0, 4)
    monStatus.BackgroundTransparency = 1
    monStatus.Font = Enum.Font.Gotham
    monStatus.TextSize = 11
    monStatus.TextXAlignment = Enum.TextXAlignment.Left
    monStatus.TextTruncate = Enum.TextTruncate.AtEnd
    monStatus.TextColor3 = Color3.fromRGB(175, 195, 225)
    monStatus.Text = "Initializing sensors..."
    monStatus.Parent = monTop

    local function makeActionBtn(parent, text, xPos, width, color)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, width, 0, 24)
        b.Position = UDim2.new(0, xPos, 0, 27)
        b.BackgroundColor3 = color
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = parent
        addCorner(b, 5)
        return b
    end

    local btnRescan = makeActionBtn(monTop, "Rescan", 8, 72, Color3.fromRGB(48, 138, 102))
    local btnAutoGlow = makeActionBtn(monTop, "Auto-Glow: ON", 86, 100, Color3.fromRGB(52, 118, 218))
    local btnClearGlow = makeActionBtn(monTop, "Clear Glow", 192, 78, Color3.fromRGB(160, 68, 72))
    local btnAudioToggle = makeActionBtn(monTop, "NearSound: OFF", 276, 104, Color3.fromRGB(70, 78, 98))
    local btnQuickDump = makeActionBtn(monTop, "Dump", 386, 66, Color3.fromRGB(84, 88, 178))

    local monList = Instance.new("ScrollingFrame")
    monList.Size = UDim2.new(1, 0, 1, -64)
    monList.Position = UDim2.new(0, 0, 0, 62)
    monList.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    monList.BorderSizePixel = 0
    monList.ScrollBarThickness = 5
    monList.CanvasSize = UDim2.new(0, 0, 0, 0)
    monList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    monList.Parent = monitorPage
    addCorner(monList, 7)

    local monLayout = Instance.new("UIListLayout")
    monLayout.Padding = UDim.new(0, 6)
    monLayout.Parent = monList
    addScrollPadding(monList)

    local DistanceLabels = {}

    function UI.RefreshMonitor()
        if State.Unloaded then
            return
        end
        for _, child in ipairs(monList:GetChildren()) do
            if child:IsA("Frame") or child:IsA("TextLabel") then
                child:Destroy()
            end
        end
        table.clear(DistanceLabels)

        local confirmedCount = countConfirmedSignals()
        local glowCount = countMap(ActiveMarkers)
        tabButtons.Monitor.Text = string.format("Live Monitor (%d)", confirmedCount)
        monStatus.Text = string.format(
            "%s:%d | Rigs:%d | Tmpl:%s | Anomalies:%d | Glow:%d",
            State.ScanRootName,
            State.CurrentRunsCount,
            State.PassengersScanned,
            State.TemplateLoaded and "OK" or "?",
            confirmedCount,
            glowCount
        )

        local list = {}
        for _, sig in pairs(ActiveSignals) do
            if sig.Confirmed or CONFIG.ShowAudioSensorsInList then
                table.insert(list, sig)
            end
        end

        if #list == 0 then
            local empty = Instance.new("TextLabel")
            empty.Size = UDim2.new(1, 0, 0, 58)
            empty.BackgroundTransparency = 1
            empty.Font = Enum.Font.Gotham
            empty.TextSize = 11
            empty.TextColor3 = Color3.fromRGB(145, 160, 185)
            empty.Text = string.format(
                "No confirmed anomaly detected yet (Rigs scanned: %d | Preload.Passenger: %s).\nClick 'Dump' if an anomaly was missed to inspect exact rig structure.",
                State.PassengersScanned,
                State.TemplateLoaded and "OK" or "Not found"
            )
            empty.TextWrapped = true
            empty.Parent = monList
            return
        end

        table.sort(list, function(a, b)
            if a.Confirmed ~= b.Confirmed then
                return a.Confirmed == true
            end
            return tostring(a.Title) < tostring(b.Title)
        end)

        for _, sig in ipairs(list) do
            local card = Instance.new("Frame")
            card.Size = UDim2.new(1, 0, 0, 52)
            card.BackgroundColor3 = Color3.fromRGB(28, 33, 47)
            card.Parent = monList
            addCorner(card, 6)

            local bar = Instance.new("Frame")
            bar.Size = UDim2.new(0, 4, 1, -10)
            bar.Position = UDim2.new(0, 5, 0, 5)
            bar.BackgroundColor3 = sig.Color or CATEGORY_COLORS.Default
            bar.BorderSizePixel = 0
            bar.Parent = card
            addCorner(bar, 2)

            local head = Instance.new("TextLabel")
            head.Size = UDim2.new(1, -96, 0, 20)
            head.Position = UDim2.new(0, 16, 0, 5)
            head.BackgroundTransparency = 1
            head.Font = Enum.Font.GothamBold
            head.TextSize = 12
            head.TextXAlignment = Enum.TextXAlignment.Left
            head.TextTruncate = Enum.TextTruncate.AtEnd
            head.TextColor3 = sig.Confirmed and Color3.fromRGB(240, 245, 255) or Color3.fromRGB(165, 175, 195)
            head.Text = string.format("%s  [%s]", sig.Title, sig.Source)
            head.Parent = card

            local sub = Instance.new("TextLabel")
            sub.Size = UDim2.new(1, -96, 0, 20)
            sub.Position = UDim2.new(0, 16, 0, 26)
            sub.BackgroundTransparency = 1
            sub.Font = Enum.Font.Gotham
            sub.TextSize = 11
            sub.TextXAlignment = Enum.TextXAlignment.Left
            sub.TextTruncate = Enum.TextTruncate.AtEnd
            sub.TextColor3 = Color3.fromRGB(168, 182, 208)
            local dist = getDistanceToCamera(sig.Target)
            sub.Text = string.format("%s  •  %s", dist and string.format("%.1fm", dist) or "?m", sig.Detail or "")
            sub.Parent = card

            DistanceLabels[sub] = sig

            if sig.Confirmed then
                local glowBtn = Instance.new("TextButton")
                glowBtn.Size = UDim2.new(0, 68, 0, 26)
                glowBtn.Position = UDim2.new(1, -76, 0.5, -13)
                glowBtn.BackgroundColor3 = Color3.fromRGB(52, 118, 218)
                glowBtn.Font = Enum.Font.GothamBold
                glowBtn.TextSize = 11
                glowBtn.TextColor3 = Color3.new(1, 1, 1)
                glowBtn.Text = "Glow"
                glowBtn.Parent = card
                addCorner(glowBtn, 5)

                glowBtn.MouseButton1Click:Connect(function()
                    if sig.Target and sig.Target.Parent then
                        attachMarker(sig.Target, sig.Label, sig.Color)
                        UI.RefreshMonitor()
                    end
                end)
            else
                local infoBadge = Instance.new("TextLabel")
                infoBadge.Size = UDim2.new(0, 68, 0, 26)
                infoBadge.Position = UDim2.new(1, -76, 0.5, -13)
                infoBadge.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
                infoBadge.Font = Enum.Font.Gotham
                infoBadge.TextSize = 10
                infoBadge.TextColor3 = Color3.fromRGB(170, 180, 200)
                infoBadge.Text = "Audio Only"
                infoBadge.Parent = card
                addCorner(infoBadge, 5)
            end
        end
    end

    btnRescan.MouseButton1Click:Connect(function()
        rescanWorld()
    end)

    btnAutoGlow.MouseButton1Click:Connect(function()
        CONFIG.AutoHighlight = not CONFIG.AutoHighlight
        btnAutoGlow.Text = CONFIG.AutoHighlight and "Auto-Glow: ON" or "Auto-Glow: OFF"
        btnAutoGlow.BackgroundColor3 = CONFIG.AutoHighlight and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(70, 78, 98)
        syncAllAutoHighlights()
        UI.RefreshMonitor()
    end)

    btnClearGlow.MouseButton1Click:Connect(function()
        clearAllMarkers()
        UI.RefreshMonitor()
    end)

    btnAudioToggle.MouseButton1Click:Connect(function()
        CONFIG.ShowAudioSensorsInList = not CONFIG.ShowAudioSensorsInList
        btnAudioToggle.Text = CONFIG.ShowAudioSensorsInList and "NearSound: LIST" or "NearSound: OFF"
        btnAudioToggle.BackgroundColor3 = CONFIG.ShowAudioSensorsInList and Color3.fromRGB(92, 108, 140) or Color3.fromRGB(70, 78, 98)
        UI.RefreshMonitor()
    end)

    btnQuickDump.MouseButton1Click:Connect(function()
        local _, msg = dumpRunsDebug()
        monStatus.Text = msg
        UI.SetStatus(msg)
    end)

    -- ========================================================================
    -- TAB 2: CODEX (83 ANOMALIES)
    -- ========================================================================
    local searchBox = Instance.new("TextBox")
    searchBox.Size = UDim2.new(1, 0, 0, 28)
    searchBox.BackgroundColor3 = Color3.fromRGB(24, 29, 42)
    searchBox.Font = Enum.Font.Gotham
    searchBox.TextSize = 12
    searchBox.TextColor3 = Color3.fromRGB(235, 242, 255)
    searchBox.PlaceholderColor3 = Color3.fromRGB(125, 138, 165)
    searchBox.PlaceholderText = "Search 83 anomalies by Name, Id, Clue, or Tip..."
    searchBox.ClearTextOnFocus = false
    searchBox.Text = ""
    searchBox.Parent = codexPage
    addCorner(searchBox, 6)
    addStroke(searchBox, Color3.fromRGB(48, 58, 82), 1, 0)

    local filterBar = Instance.new("Frame")
    filterBar.Size = UDim2.new(1, 0, 0, 26)
    filterBar.Position = UDim2.new(0, 0, 0, 34)
    filterBar.BackgroundTransparency = 1
    filterBar.Parent = codexPage

    local filterLayout = Instance.new("UIListLayout")
    filterLayout.FillDirection = Enum.FillDirection.Horizontal
    filterLayout.Padding = UDim.new(0, 4)
    filterLayout.Parent = filterBar

    local filterCategories = {
        { Key = "All", Label = "All", Width = 44 },
        { Key = "Distorted Limb", Label = "Limb", Width = 60 },
        { Key = "Illogical Motion", Label = "Motion", Width = 66 },
        { Key = "Supernatural", Label = "Supernatural", Width = 92 },
        { Key = "Event", Label = "Event", Width = 58 },
    }
    local filterBtns = {}

    local codexList = Instance.new("ScrollingFrame")
    codexList.Size = UDim2.new(1, 0, 1, -68)
    codexList.Position = UDim2.new(0, 0, 0, 66)
    codexList.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    codexList.BorderSizePixel = 0
    codexList.ScrollBarThickness = 5
    codexList.CanvasSize = UDim2.new(0, 0, 0, 0)
    codexList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    codexList.Parent = codexPage
    addCorner(codexList, 7)

    local codexLayout = Instance.new("UIListLayout")
    codexLayout.Padding = UDim.new(0, 5)
    codexLayout.Parent = codexList
    addScrollPadding(codexList)

    local CodexCards = {}
    for _, entry in ipairs(ANOMALY_DB) do
        local card = Instance.new("Frame")
        card.Size = UDim2.new(1, 0, 0, 58)
        card.BackgroundColor3 = Color3.fromRGB(28, 33, 47)
        card.Parent = codexList
        addCorner(card, 6)

        local accent = Instance.new("Frame")
        accent.Size = UDim2.new(0, 4, 1, -10)
        accent.Position = UDim2.new(0, 5, 0, 5)
        accent.BackgroundColor3 = CATEGORY_COLORS[entry.Category] or CATEGORY_COLORS.Default
        accent.BorderSizePixel = 0
        accent.Parent = card
        addCorner(accent, 2)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -20, 0, 18)
        title.Position = UDim2.new(0, 15, 0, 4)
        title.BackgroundTransparency = 1
        title.Font = Enum.Font.GothamBold
        title.TextSize = 12
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextTruncate = Enum.TextTruncate.AtEnd
        title.TextColor3 = Color3.fromRGB(240, 245, 255)
        title.Parent = card

        local tip = Instance.new("TextLabel")
        tip.Size = UDim2.new(1, -20, 0, 30)
        tip.Position = UDim2.new(0, 15, 0, 23)
        tip.BackgroundTransparency = 1
        tip.Font = Enum.Font.Gotham
        tip.TextSize = 11
        tip.TextWrapped = true
        tip.TextXAlignment = Enum.TextXAlignment.Left
        tip.TextYAlignment = Enum.TextYAlignment.Top
        tip.TextColor3 = Color3.fromRGB(168, 182, 208)
        tip.Text = string.format("Clue: %s  |  Tip: %s", entry.Clue, entry.Tip)
        tip.Parent = card

        local searchBlob = string.lower(table.concat({
            entry.Id,
            entry.Name,
            entry.Category,
            entry.Clue,
            entry.Tip,
        }, " "))

        table.insert(CodexCards, {
            Entry = entry,
            Frame = card,
            TitleLabel = title,
            SearchBlob = searchBlob,
        })
    end

    function UI.RefreshCodex()
        if State.Unloaded then
            return
        end
        local q = string.lower(trim(State.SearchQuery))
        for _, item in ipairs(CodexCards) do
            local catMatch = (State.CategoryFilter == "All") or (item.Entry.Category == State.CategoryFilter)
            local textMatch = (q == "") or (string.find(item.SearchBlob, q, 1, true) ~= nil)
            item.Frame.Visible = catMatch and textMatch

            local discovered = Session.Discovered[item.Entry.Id] or Session.Discovered[string.lower(item.Entry.Name)]
            local tag = ""
            if discovered then
                tag = " [FOUND]"
            elseif item.Entry.Limited then
                tag = " [" .. tostring(item.Entry.Limited.Label or "LIMITED") .. "]"
            end
            item.TitleLabel.Text = string.format("%s (%s)  •  %s%s", item.Entry.Name, item.Entry.Id, item.Entry.Category, tag)
            item.TitleLabel.TextColor3 = discovered and Color3.fromRGB(115, 240, 165) or Color3.fromRGB(240, 245, 255)
        end
    end

    for _, f in ipairs(filterCategories) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, f.Width, 1, 0)
        b.BackgroundColor3 = (f.Key == "All") and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(30, 35, 50)
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = f.Label
        b.Parent = filterBar
        addCorner(b, 5)
        filterBtns[f.Key] = b

        b.MouseButton1Click:Connect(function()
            State.CategoryFilter = f.Key
            for k, btn in pairs(filterBtns) do
                btn.BackgroundColor3 = (k == f.Key) and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(30, 35, 50)
            end
            UI.RefreshCodex()
        end)
    end

    searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        State.SearchQuery = searchBox.Text
        UI.RefreshCodex()
    end)

    -- ========================================================================
    -- TAB 3: TELEMETRY & TOOLS
    -- ========================================================================
    local telSummary = Instance.new("TextLabel")
    telSummary.Size = UDim2.new(1, 0, 0, 44)
    telSummary.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    telSummary.Font = Enum.Font.GothamBold
    telSummary.TextSize = 12
    telSummary.TextColor3 = Color3.fromRGB(220, 232, 255)
    telSummary.TextWrapped = true
    telSummary.Parent = telemetryPage
    addCorner(telSummary, 7)

    local telBtnRow = Instance.new("Frame")
    telBtnRow.Size = UDim2.new(1, 0, 0, 30)
    telBtnRow.Position = UDim2.new(0, 0, 0, 50)
    telBtnRow.BackgroundTransparency = 1
    telBtnRow.Parent = telemetryPage

    local telBtnLayout = Instance.new("UIListLayout")
    telBtnLayout.FillDirection = Enum.FillDirection.Horizontal
    telBtnLayout.Padding = UDim.new(0, 5)
    telBtnLayout.Parent = telBtnRow

    local function makeTelBtn(text, width, color)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, width, 1, 0)
        b.BackgroundColor3 = color
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = telBtnRow
        addCorner(b, 6)
        return b
    end

    local btnExport = makeTelBtn("Export JSON", 92, Color3.fromRGB(84, 88, 178))
    local btnDumpRuns = makeTelBtn("Dump Runs", 84, Color3.fromRGB(48, 138, 102))
    local btnTestHit = makeTelBtn("Test Hit", 72, Color3.fromRGB(52, 118, 218))
    local btnTestMiss = makeTelBtn("Test Miss", 76, Color3.fromRGB(165, 115, 42))
    local btnUnload = makeTelBtn("Unload", 68, Color3.fromRGB(165, 62, 68))

    local telStatus = Instance.new("TextLabel")
    telStatus.Size = UDim2.new(1, 0, 0, 20)
    telStatus.Position = UDim2.new(0, 0, 0, 84)
    telStatus.BackgroundTransparency = 1
    telStatus.Font = Enum.Font.Gotham
    telStatus.TextSize = 11
    telStatus.TextXAlignment = Enum.TextXAlignment.Left
    telStatus.TextColor3 = Color3.fromRGB(160, 180, 210)
    telStatus.Text = "Toggle Key: RightShift | Mounted to: " .. mountedParent.Name
    telStatus.Parent = telemetryPage

    local logList = Instance.new("ScrollingFrame")
    logList.Size = UDim2.new(1, 0, 1, -110)
    logList.Position = UDim2.new(0, 0, 0, 108)
    logList.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    logList.BorderSizePixel = 0
    logList.ScrollBarThickness = 5
    logList.CanvasSize = UDim2.new(0, 0, 0, 0)
    logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    logList.Parent = telemetryPage
    addCorner(logList, 7)

    local logLayout = Instance.new("UIListLayout")
    logLayout.Padding = UDim.new(0, 4)
    logLayout.Parent = logList
    addScrollPadding(logList)

    function UI.SetStatus(msg)
        telStatus.Text = tostring(msg)
    end

    function UI.RefreshTelemetry()
        if State.Unloaded then
            return
        end
        local total = Session.Hits + Session.Misses
        local acc = total > 0 and math.floor((Session.Hits / total) * 1000) / 10 or 0
        telSummary.Text = string.format(
            "Hits: %d  |  Misses: %d  |  Accuracy: %.1f%%\nCoins Parsed: %d  |  Discovered: %d / %d",
            Session.Hits,
            Session.Misses,
            acc,
            Session.TotalCoinsParsed,
            countMap(Session.Discovered),
            #ANOMALY_DB
        )

        for _, child in ipairs(logList:GetChildren()) do
            if child:IsA("TextLabel") then
                child:Destroy()
            end
        end

        if #Session.HintLogs == 0 then
            local empty = Instance.new("TextLabel")
            empty.Size = UDim2.new(1, 0, 0, 30)
            empty.BackgroundTransparency = 1
            empty.Font = Enum.Font.Gotham
            empty.TextSize = 11
            empty.TextColor3 = Color3.fromRGB(135, 148, 172)
            empty.Text = "No ReplicatedStorage.Remotes.Hint events captured yet."
            empty.Parent = logList
            return
        end

        for _, entry in ipairs(Session.HintLogs) do
            local row = Instance.new("TextLabel")
            row.Size = UDim2.new(1, 0, 0, 22)
            row.BackgroundColor3 = Color3.fromRGB(28, 33, 47)
            row.Font = Enum.Font.Gotham
            row.TextSize = 11
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.TextTruncate = Enum.TextTruncate.AtEnd
            row.TextColor3 = Color3.fromRGB(215, 226, 248)
            row.Text = string.format(" [%.1fs] [%s] %s", entry.Time, entry.Category, string.gsub(entry.RawMessage, "\n", " | "))
            row.Parent = logList
            addCorner(row, 4)
        end
    end

    btnExport.MouseButton1Click:Connect(function()
        local _, msg = exportTelemetryJSON()
        UI.SetStatus(msg)
    end)

    btnDumpRuns.MouseButton1Click:Connect(function()
        local _, msg = dumpRunsDebug()
        UI.SetStatus(msg)
    end)

    btnTestHit.MouseButton1Click:Connect(function()
        local _, msg = replayLocalHint("Hit")
        UI.SetStatus(msg)
    end)

    btnTestMiss.MouseButton1Click:Connect(function()
        local _, msg = replayLocalHint("Miss")
        UI.SetStatus(msg)
    end)

    local function setMinimized(minimized)
        State.Minimized = minimized
        body.Visible = not minimized
        main.Size = minimized and UDim2.new(0, 480, 0, 38) or UDim2.new(0, 480, 0, 380)
        minBtn.Text = minimized and "+" or "-"
    end

    minBtn.MouseButton1Click:Connect(function()
        setMinimized(not State.Minimized)
    end)

    hideBtn.MouseButton1Click:Connect(function()
        State.UIVisible = false
        gui.Enabled = false
    end)

    trackConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not gameProcessed and input.KeyCode == CONFIG.ToggleKey then
            State.UIVisible = not State.UIVisible
            gui.Enabled = State.UIVisible
        end
    end))

    task.spawn(function()
        while not State.Unloaded do
            task.wait(CONFIG.ScanIntervalSeconds)
            if State.Unloaded then
                break
            end
            pcall(scanRunsForAnomalies)
            if gui.Enabled and not State.Minimized and State.ActiveTab == "Monitor" then
                for label, sig in pairs(DistanceLabels) do
                    if label.Parent and sig.Target and sig.Target.Parent then
                        local dist = getDistanceToCamera(sig.Target)
                        label.Text = string.format("%s  •  %s", dist and string.format("%.1fm", dist) or "?m", sig.Detail or "")
                    end
                end
            end
        end
    end)

    local function unloadAll()
        if State.Unloaded then
            return
        end
        State.Unloaded = true
        for _, conn in ipairs(Connections) do
            pcall(function()
                conn:Disconnect()
            end)
        end
        table.clear(Connections)
        clearAllMarkers()
        table.clear(ActiveSignals)
        table.clear(NotifiedSignalKeys)
        if gui and gui.Parent then
            pcall(gui.Destroy, gui)
        end
        env.FTA_Hub = nil
        env.FTA_Hub_Cleanup = nil
    end

    btnUnload.MouseButton1Click:Connect(unloadAll)

    env.FTA_Hub_Cleanup = unloadAll
    env.FTA_Hub = {
        Unload = unloadAll,
        Rescan = rescanWorld,
        DumpRunsDebug = dumpRunsDebug,
        ClearHighlights = clearAllMarkers,
        ExportJSON = exportTelemetryJSON,
        LookupAnomaly = lookupCodex,
        ReplayLocalHint = replayLocalHint,
        ToggleUI = function()
            State.UIVisible = not State.UIVisible
            gui.Enabled = State.UIVisible
            return State.UIVisible
        end,
        GetStats = function()
            return {
                Hits = Session.Hits,
                Misses = Session.Misses,
                TotalCoinsParsed = Session.TotalCoinsParsed,
                Discovered = Session.Discovered,
                PassengersScanned = State.PassengersScanned,
                TemplateLoaded = State.TemplateLoaded,
                ConfirmedSignals = countConfirmedSignals(),
                ActiveMarkers = countMap(ActiveMarkers),
                CodexCount = #ANOMALY_DB,
            }
        end,
    }

    switchTab("Monitor")
    UI.RefreshCodex()
    UI.RefreshTelemetry()
    UI.RefreshMonitor()
end

-- ============================================================================
-- 12. BOOTSTRAP
-- ============================================================================
local okUI, errUI = pcall(buildUI)
if not okUI then
    warn("[FTA Hub] UI initialization error:", errUI)
end
pcall(initSensors)
pcall(rescanWorld)
 -> PlayerGui fallback)
      - Car-scoped Passengers scanner (workspace.Runs.<Run>.<Car>.Passengers["..."])
      - Baseline template fingerprinting via ReplicatedStorage.Preload.Passenger.Passenger
      - Nightmare Dust watcher (workspace.NightmareDust.ParticleEmitter)
      - Strict Anomaly-Only Glow (NearSound never auto-glows):
          1. Direct client triggers (Runs.Notebook.NameWrite, LiveFeed tag, explicit attributes/tags)
          2. NightmareDust active event / nearest passenger check
          3. Head.FakeHead & car-consensus outlier checks on Passenger models:
             Part Size / SpecialMesh.Scale, FakeHead presence/offset/rotation,
             Motor6D C0 & Transform, Weld C0, Transparency, Extra/Missing parts,
             HeadTurn/CeilingBend, Backwards/Hover, ParticleEmitter/Light outliers
      - Live UI Alert Banner + Tab Badge + One-Click Diagnostic Dump

    Usage (GitHub Raw):
      loadstring(game:HttpGet("https://raw.githubusercontent.com/Kurumitokis/miraya/refs/heads/main/find-the-anomaly-repo/Main.lua"))()

    Controls:
      - Toggle UI: RightShift (or getgenv().FTA_Hub.ToggleUI())
      - Unload:    getgenv().FTA_Hub.Unload()
    ============================================================================
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env.FTA_Hub_Cleanup) == "function" then
    pcall(env.FTA_Hub_Cleanup)
end

local LocalPlayer = Players.LocalPlayer

-- ============================================================================
-- 1. CONFIGURATION
-- ============================================================================
local CONFIG = {
    ToggleKey = Enum.KeyCode.RightShift,
    AutoHighlight = true,
    ShowAudioSensorsInList = false, -- NearSound is shared audio (pen clicks, etc.); never auto-glows
    EnableRigOutlierChecks = true,
    ScanIntervalSeconds = 0.45,
    HighlightMaxActive = 24,
    DedupeWindow = 0.4,
    ReplayCooldown = 0.25,
    OutputFile = "FTA_Telemetry.json",
    DebugFile = "FTA_RunsDebug.txt",
    WaitTimeout = 30,
}

local CATEGORY_COLORS = {
    ["Distorted Limb"] = Color3.fromRGB(255, 108, 92),
    ["Illogical Motion"] = Color3.fromRGB(255, 194, 72),
    ["Supernatural"] = Color3.fromRGB(168, 120, 255),
    ["Event"] = Color3.fromRGB(72, 198, 255),
    ["Sensor"] = Color3.fromRGB(130, 145, 170),
    ["Default"] = Color3.fromRGB(140, 175, 255),
}

-- ============================================================================
-- 2. ANOMALY CODEX (83 VERIFIED ENTRIES)
-- ============================================================================
local ANOMALY_DB = {
    {
        Id = "HeadTurn",
        Name = "Owl Neck",
        Category = "Distorted Limb",
        Clue = "Some necks turn further than they should.",
        Tip = "Heads only turn so far."
    },
    {
        Id = "LongNeck",
        Name = "The Stretcher",
        Category = "Distorted Limb",
        Clue = "Watch the gap between collar and head.",
        Tip = "Mind the gap between collar and head."
    },
    {
        Id = "Folded",
        Name = "Folded Man",
        Category = "Distorted Limb",
        Clue = "Legs belong on the floor.",
        Tip = "Where are their legs?"
    },
    {
        Id = "ArmBend",
        Name = "Backhand",
        Category = "Distorted Limb",
        Clue = "Shoulders only bend one way.",
        Tip = "Shoulders bend one way. Check them."
    },
    {
        Id = "Twitch",
        Name = "The Twitcher",
        Category = "Distorted Limb",
        Clue = "Nervous? Or broken?",
        Tip = "Watch for a sudden twitch."
    },
    {
        Id = "Watcher",
        Name = "The Watcher",
        Category = "Illogical Motion",
        Clue = "It only moves when you look away.",
        Tip = "Look away. Then look back."
    },
    {
        Id = "Mirror",
        Name = "Copycat",
        Category = "Illogical Motion",
        Clue = "Turn your head. Does someone follow?",
        Tip = "Turn your head. Who follows?"
    },
    {
        Id = "BackwardPhone",
        Name = "Wrong Screen",
        Category = "Illogical Motion",
        Clue = "Who reads a screen facing away?",
        Tip = "Which way do the screens face?"
    },
    {
        Id = "Stutter",
        Name = "Lag",
        Category = "Supernatural",
        Clue = "Reality skips a frame.",
        Tip = "Someone skips like a glitch."
    },
    {
        Id = "Teleport",
        Name = "Seat Thief",
        Category = "Supernatural",
        Clue = "Weren\'t they sitting somewhere else?",
        Tip = "Remember who sat where."
    },
    {
        Id = "Smile",
        Name = "The Grin",
        Category = "Supernatural",
        Clue = "Faces don\'t appear out of nowhere.",
        Tip = "Study every face."
    },
    {
        Id = "Hover",
        Name = "Levitator",
        Category = "Supernatural",
        Clue = "Everyone sits on the seat. Almost.",
        Tip = "Look under them."
    },
    {
        Id = "LongArm",
        Name = "Long Reach",
        Category = "Distorted Limb",
        Clue = "Count where the fingertips end.",
        Tip = "One arm is longer than it should be."
    },
    {
        Id = "Whisper",
        Name = "The Murmur",
        Category = "Supernatural",
        Clue = "Nobody here is talking. Listen anyway.",
        Tip = "Stand still. Listen."
    },
    {
        Id = "Pale",
        Name = "Cold Skin",
        Category = "Supernatural",
        Clue = "Some passengers look drained of life.",
        Tip = "Someone looks lifeless."
    },
    {
        Id = "NoReflection",
        Name = "No Reflection",
        Category = "Supernatural",
        Clue = "Check the windows. Everyone shows up in the glass. Almost everyone.",
        Tip = "Check the windows."
    },
    {
        Id = "PhoneFace",
        Name = "Caller ID",
        Category = "Supernatural",
        Clue = "Look at what\'s on their screen.",
        Tip = "Peek at their screens."
    },
    {
        Id = "UpsideCall",
        Name = "Wrong Way Up",
        Category = "Illogical Motion",
        Clue = "Which end goes to the ear?",
        Tip = "How are the phones held?"
    },
    {
        Id = "EndlessSip",
        Name = "Bottomless Cup",
        Category = "Illogical Motion",
        Clue = "That\'s a very long sip.",
        Tip = "That sip is taking too long."
    },
    {
        Id = "NoShrink",
        Name = "Endless Lunch",
        Category = "Illogical Motion",
        Clue = "Every other sandwich gets smaller.",
        Tip = "Does the food ever shrink?"
    },
    {
        Id = "PoleWrap",
        Name = "Boneless Grip",
        Category = "Distorted Limb",
        Clue = "Hands hold poles. They don\'t wrap around them.",
        Tip = "Look at the hands on the poles."
    },
    {
        Id = "NoWatch",
        Name = "Phantom Watch",
        Category = "Illogical Motion",
        Clue = "Checking the time on what?",
        Tip = "Check their wrists."
    },
    {
        Id = "HandsStretch",
        Name = "Long Grief",
        Category = "Distorted Limb",
        Clue = "Hands should stay on the head they\'re holding.",
        Tip = "Trace the hands back to the head."
    },
    {
        Id = "DeepBag",
        Name = "Bottomless Bag",
        Category = "Distorted Limb",
        Clue = "How deep does that bag go?",
        Tip = "How deep does that hand go?"
    },
    {
        Id = "ArmsThrough",
        Name = "Through and Through",
        Category = "Distorted Limb",
        Clue = "Folded hands rest on the stomach. Not inside it.",
        Tip = "Where do the folded hands end up?"
    },
    {
        Id = "PageTurn",
        Name = "Self-Reading Paper",
        Category = "Supernatural",
        Clue = "Pages need hands to turn.",
        Tip = "Who\'s turning the pages?"
    },
    {
        Id = "NameNotebook",
        Name = "Familiar Handwriting",
        Category = "Supernatural",
        Clue = "Read what they\'re writing. It\'s about you.",
        Tip = "Read what they\'re writing."
    },
    {
        Id = "Translucent",
        Name = "See-Through",
        Category = "Supernatural",
        Clue = "Can you see the seat through them?",
        Tip = "Look through the passengers."
    },
    {
        Id = "PenSpin",
        Name = "Click Click Click",
        Category = "Supernatural",
        Clue = "Get close. Listen to the pen.",
        Tip = "Get close to the pens. Listen."
    },
    {
        Id = "FloatBook",
        Name = "Weightless Read",
        Category = "Supernatural",
        Clue = "Books rest in hands.",
        Tip = "What\'s holding that book up?"
    },
    {
        Id = "BreathingBag",
        Name = "Breathing Luggage",
        Category = "Supernatural",
        Clue = "Bags don\'t breathe.",
        Tip = "Keep an eye on the bags."
    },
    {
        Id = "CeilingBend",
        Name = "Look Up",
        Category = "Distorted Limb",
        Clue = "Staring at the ceiling is fine. Seeing your own back isn\'t.",
        Tip = "Heads shouldn\'t bend back that far."
    },
    {
        Id = "BalloonHead",
        Name = "Balloon Head",
        Category = "Distorted Limb",
        Clue = "Heads don\'t breathe.",
        Tip = "Watch the heads. One swells."
    },
    {
        Id = "SleepDrop",
        Name = "Dead Asleep",
        Category = "Distorted Limb",
        Clue = "Heads nod. They don\'t fall.",
        Tip = "Look closer at the sleepers."
    },
    {
        Id = "HeadphoneScream",
        Name = "Bad Playlist",
        Category = "Supernatural",
        Clue = "What are they listening to? Get closer.",
        Tip = "Lean in to the headphones."
    },
    {
        Id = "UprightReflection",
        Name = "Straight Reflection",
        Category = "Supernatural",
        Clue = "Asleep in the seat, wide awake in the glass.",
        Tip = "Compare sleepers to their reflections."
    },
    {
        Id = "BackFace",
        Name = "Back of the Head",
        Category = "Supernatural",
        Clue = "Check the reflection behind them.",
        Tip = "Check the glass behind them."
    },
    {
        Id = "FaceSlide",
        Name = "Wandering Face",
        Category = "Supernatural",
        Clue = "Faces stay on the front of heads.",
        Tip = "Faces should stay put."
    },
    {
        Id = "WideMouth",
        Name = "Ear to Ear",
        Category = "Supernatural",
        Clue = "Some smiles go too far.",
        Tip = "Look closely at the smiles."
    },
    {
        Id = "HeadFollow",
        Name = "Sudden Stare",
        Category = "Illogical Motion",
        Clue = "Every few seconds, a head snaps toward you.",
        Tip = "Watch for a head that snaps."
    },
    {
        Id = "NeckJut",
        Name = "Neck Out",
        Category = "Distorted Limb",
        Clue = "Heads stay on top of necks.",
        Tip = "Check how heads sit on necks."
    },
    {
        Id = "ReflectionLook",
        Name = "Watching Glass",
        Category = "Supernatural",
        Clue = "Their reflection is looking at you.",
        Tip = "Where are the reflections looking?"
    },
    {
        Id = "ReflectionFace",
        Name = "Glass Face",
        Category = "Supernatural",
        Clue = "A face in the window that belongs to no one.",
        Tip = "Watch the glass beside them."
    },
    {
        Id = "ThirdArm",
        Name = "Extra Hand",
        Category = "Distorted Limb",
        Clue = "Count the arms.",
        Tip = "Count the arms."
    },
    {
        Id = "BackKnees",
        Name = "Wrong Knees",
        Category = "Distorted Limb",
        Clue = "Knees bend one way.",
        Tip = "Knees bend one way."
    },
    {
        Id = "WristSpin",
        Name = "Loose Wrist",
        Category = "Distorted Limb",
        Clue = "Watch the hands closely.",
        Tip = "Watch the wrists."
    },
    {
        Id = "Backwards",
        Name = "Wrong Way Round",
        Category = "Illogical Motion",
        Clue = "Seats face one way.",
        Tip = "Who\'s facing the wrong way?"
    },
    {
        Id = "LongLimbs",
        Name = "Uneven",
        Category = "Distorted Limb",
        Clue = "Compare their arms. Then their legs.",
        Tip = "One arm and one leg are longer than the others."
    },
    {
        Id = "SoulLeak",
        Name = "Out of Body",
        Category = "Supernatural",
        Clue = "Something keeps trying to leave them.",
        Tip = "Something rises out of them."
    },
    {
        Id = "StandDark",
        Name = "Night Stand",
        Category = "Supernatural",
        Clue = "Watch them when the lights go out.",
        Tip = "Watch them when the lights die."
    },
    {
        Id = "DarkVisible",
        Name = "Afterglow",
        Category = "Supernatural",
        Clue = "In the dark, nobody should be visible.",
        Tip = "Nobody should be visible in the dark."
    },
    {
        Id = "GlowEyes",
        Name = "Night Eyes",
        Category = "Supernatural",
        Clue = "Look for eyes in the dark.",
        Tip = "When the lights go out, look for glowing eyes."
    },
    {
        Id = "DarkPose",
        Name = "Shuffle",
        Category = "Supernatural",
        Clue = "Remember how they sat before the lights went out.",
        Tip = "Memorize poses before the blackout."
    },
    {
        Id = "Ev_SixSeven",
        Name = "Off Beat",
        Category = "Event",
        Clue = "67 event. One of them can\'t do the gesture right.",
        Tip = "Watch the gestures."
    },
    {
        Id = "Ev_Run",
        Name = "The Runner",
        Category = "Event",
        Clue = "RUN event. Get distance, turn around, shoot.",
        Tip = "Back off, turn, shoot."
    },
    {
        Id = "Ev_Empty",
        Name = "Ceiling Crawler",
        Category = "Event",
        Clue = "Empty or not? Look up.",
        Tip = "Look up."
    },
    {
        Id = "Ev_Ticket",
        Name = "Fare Dodger",
        Category = "Event",
        Clue = "Ticket check. One of them does not like being asked.",
        Tip = "Watch who the conductor stops at. Then you have 10 seconds."
    },
    {
        Id = "Ev_Follower",
        IndexHidden = true,
        Name = "The Ambush",
        Category = "Event",
        Clue = "One of them is only waiting. At any moment it snaps and lunges at someone, watched or not.",
        Tip = "Shoot the one that lunges before it reaches anyone."
    },
    {
        Id = "Ev_Parasite",
        IndexHidden = true,
        Name = "Hitchhiker",
        Category = "Event",
        Clue = "It never stays in one body. Watch where it lands.",
        Tip = "Shoot the body it is in right now."
    },
    {
        Id = "Ev_Decouple",
        IndexHidden = true,
        Name = "Loose End",
        Category = "Event",
        Clue = "The car splits in two. Something stands on the half that is leaving.",
        Tip = "Shoot it before the timer runs out."
    },
    {
        Id = "Ev_Brake",
        IndexHidden = true,
        Name = "Dead Stop",
        Category = "Event",
        Clue = "Emergency brake. You wake up on the floor. Something is running at you.",
        Tip = "Mash to get up, then shoot."
    },
    {
        Id = "Ev_Birthday",
        Name = "Uninvited",
        Category = "Event",
        Clue = "Birthday event. Everyone claps. Except one.",
        Tip = "Who isn\'t clapping?"
    },
    {
        Id = "Ev_Clones",
        Name = "Misprint",
        Category = "Event",
        Clue = "Clones event. Find the one detail that\'s different.",
        Tip = "Spot the one difference."
    },
    {
        Id = "Ev_NightShift",
        Name = "Light Sleeper",
        Category = "Event",
        Clue = "Night Shift event. Walk past them. One head follows you.",
        Tip = "Walk past the sleepers. Watch their heads."
    },
    {
        Id = "Ev_Frozen",
        Name = "Still Breathing",
        Category = "Event",
        Clue = "Frozen event. Time stopped. One chest still moves.",
        Tip = "One chest still moves."
    },
    {
        Id = "Ev_Doppelganger",
        Name = "Doppelganger",
        Category = "Event",
        Clue = "It\'s wearing your face.",
        Tip = "That face looks familiar."
    },
    {
        Id = "Ev_Mannequins",
        Name = "Display Model",
        Category = "Event",
        Clue = "Mannequins event. Plastic doesn\'t breathe.",
        Tip = "One mannequin is breathing."
    },
    {
        Id = "TallHead",
        Name = "Tall Order",
        Category = "Distorted Limb",
        Clue = "Heads only grow so tall.",
        Tip = "Check how tall the heads are."
    },
    {
        Id = "BagHand",
        Name = "Carry-On",
        Category = "Supernatural",
        Clue = "Something in that bag wants out.",
        Tip = "Watch the bags. Something reaches out."
    },
    {
        Id = "LiveFeed",
        Name = "Live Feed",
        Category = "Supernatural",
        Clue = "Look at their screen. You\'re on it.",
        Tip = "Peek at the phones. Who\'s filming you?"
    },
    {
        Id = "LegSwap",
        Name = "Leg Swap",
        Category = "Illogical Motion",
        Clue = "Crossed legs don\'t switch by themselves.",
        Tip = "Watch the crossed legs."
    },
    {
        Id = "ReversedPen",
        Name = "Wrong End",
        Category = "Illogical Motion",
        Clue = "Which end of the pen touches the paper?",
        Tip = "How are the pens held?"
    },
    {
        Id = "UpsideCoffee",
        Name = "Upside Cup",
        Category = "Illogical Motion",
        Clue = "That cup is upside down. Where\'s the spill?",
        Tip = "Check how the cups are held."
    },
    {
        Id = "UpsidePaper",
        Name = "Topsy-Turvy",
        Category = "Illogical Motion",
        Clue = "¿sᴉɥʇ pɐǝɹ noʎ uɐƆ",
        Tip = "Check how the newspapers are held."
    },
    {
        Id = "ColdBreath",
        Name = "Cold Breath",
        Category = "Supernatural",
        Clue = "Nobody\'s breath should show in a warm car.",
        Tip = "Watch for breath in the air.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Gingerbread",
        Name = "Second Helping",
        Category = "Illogical Motion",
        Clue = "Every cookie gets smaller. One never does.",
        Tip = "Does every cookie shrink?",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "PocketSnowman",
        Name = "Pocket Snowman",
        Category = "Illogical Motion",
        Clue = "A toy snowman should never look back at you.",
        Tip = "Look away, then check the snowmen.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "BoilingCup",
        Name = "Boiling Cup",
        Category = "Illogical Motion",
        Clue = "Nobody sips a drink that is still boiling.",
        Tip = "Look into the cups of cocoa.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "WrongYear",
        Name = "Wrong Year",
        Category = "Illogical Motion",
        Clue = "Every party hat shows the new year. One is a year ahead.",
        Tip = "Read the year on every party hat.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "FrostTouch",
        Name = "Frost Touch",
        Category = "Supernatural",
        Clue = "A warm hand should never freeze the pole it holds.",
        Tip = "Watch the poles where people hold on.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Ev_Candlelight",
        Name = "Red Flame",
        Category = "Event",
        Clue = "Candlelight event. Every flame burns gold. One turns red.",
        Tip = "Watch the flames.",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Ev_ColdSnap",
        Name = "Warm Blooded",
        Category = "Event",
        Clue = "Cold Snap event. Everyone shivers. One doesn\'t feel the cold.",
        Tip = "Whose breath doesn\'t show?",
        Limited = {
            From = 1797292800,
            To = 1800057600,
            Label = "UNTIL JAN 15"
        }
    },
    {
        Id = "Follower",
        IndexHidden = true,
        Name = "The Ambush",
        Category = "Supernatural",
        Clue = "It sits perfectly still until it suddenly lunges.",
        Tip = "Be ready to shoot the moment it moves."
    }
}

local CodexById = {}
local CodexByNameLower = {}
for _, entry in ipairs(ANOMALY_DB) do
    if entry.Id then
        CodexById[entry.Id] = entry
    end
    if entry.Name then
        CodexByNameLower[string.lower(entry.Name)] = entry
    end
end

-- ============================================================================
-- 3. RUNTIME STATE & CLEANUP REGISTRY
-- ============================================================================
local State = {
    Unloaded = false,
    StartedAt = os.clock(),
    UIVisible = true,
    Minimized = false,
    ActiveTab = "Monitor",
    SearchQuery = "",
    CategoryFilter = "All",
    CurrentRunsCount = 0,
    PassengersScanned = 0,
    TemplateLoaded = false,
    ScanRootName = "Runs",
    LastRunEvent = "Waiting for Runs...",
    LastFireClock = 0,
    LastDedupeKey = "",
    LastDedupeClock = 0,
    MonitorRefreshPending = false,
}

local Session = {
    Hits = 0,
    Misses = 0,
    TotalCoinsParsed = 0,
    Discovered = {},
    WrongTargets = {},
    HintLogs = {},
}

local Connections = {}
local ActiveSignals = {}
local ActiveMarkers = {}
local NotifiedSignalKeys = {}

local InstanceIds = setmetatable({}, { __mode = "k" })
local NextInstanceUid = 0

local function getInstanceKey(prefix, inst)
    local uid = InstanceIds[inst]
    if not uid then
        NextInstanceUid += 1
        uid = NextInstanceUid
        InstanceIds[inst] = uid
    end
    return prefix .. ":" .. tostring(uid)
end

local function trackConnection(conn)
    if conn then
        table.insert(Connections, conn)
    end
    return conn
end

local function trim(str)
    return (tostring(str or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function countMap(tbl)
    local n = 0
    for _ in pairs(tbl) do
        n += 1
    end
    return n
end

local function countConfirmedSignals()
    local n = 0
    for _, sig in pairs(ActiveSignals) do
        if sig.Confirmed then
            n += 1
        end
    end
    return n
end

local function median(values)
    local n = #values
    if n == 0 then
        return nil
    end
    table.sort(values)
    if n % 2 == 1 then
        return values[(n + 1) / 2]
    else
        return (values[n / 2] + values[n / 2 + 1]) * 0.5
    end
end

local function cframeAngleDeg(cfA, cfB)
    local dotLook = math.clamp(cfA.LookVector:Dot(cfB.LookVector), -1, 1)
    local dotUp = math.clamp(cfA.UpVector:Dot(cfB.UpVector), -1, 1)
    local angLook = math.deg(math.acos(dotLook))
    local angUp = math.deg(math.acos(dotUp))
    return math.max(angLook, angUp)
end

local function isPlayerCharacter(inst)
    if not inst then
        return false
    end
    if inst:IsA("Model") and Players:GetPlayerFromCharacter(inst) ~= nil then
        return true
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        if char and (inst == char or inst:IsDescendantOf(char)) then
            return true
        end
    end
    return false
end

local function resolveWorldPosition(inst)
    if not inst or not inst.Parent then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst.Position
    elseif inst:IsA("Attachment") then
        return inst.WorldPosition
    elseif inst:IsA("Model") then
        local ok, cf = pcall(inst.GetPivot, inst)
        if ok and typeof(cf) == "CFrame" then
            return cf.Position
        end
        local part = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position or nil
    else
        local ancestorPart = inst:FindFirstAncestorWhichIsA("BasePart")
        if ancestorPart then
            return ancestorPart.Position
        end
        local ancestorModel = inst:FindFirstAncestorWhichIsA("Model")
        if ancestorModel then
            return resolveWorldPosition(ancestorModel)
        end
    end
    return nil
end

local function getDistanceToCamera(inst)
    local cam = Workspace.CurrentCamera
    local pos = resolveWorldPosition(inst)
    if cam and pos then
        return (pos - cam.CFrame.Position).Magnitude
    end
    return nil
end

-- ============================================================================
-- 4. HIGHLIGHT & BILLBOARD MARKER MANAGER (CONFIRMED ANOMALIES ONLY)
-- ============================================================================
local function clearMarker(target)
    local marker = ActiveMarkers[target]
    if not marker then
        return
    end
    if marker.Highlight and marker.Highlight.Parent then
        pcall(marker.Highlight.Destroy, marker.Highlight)
    end
    if marker.Billboard and marker.Billboard.Parent then
        pcall(marker.Billboard.Destroy, marker.Billboard)
    end
    ActiveMarkers[target] = nil
end

local function clearAllMarkers()
    for target in pairs(ActiveMarkers) do
        clearMarker(target)
    end
end

local function resolveMarkerAdornee(inst)
    if not inst or not inst.Parent then
        return nil, nil
    end
    if inst:IsA("Model") then
        local part = inst.PrimaryPart or inst:FindFirstChild("Head") or inst:FindFirstChildWhichIsA("BasePart", true)
        return inst, part
    elseif inst:IsA("BasePart") then
        return inst, inst
    elseif inst:IsA("Attachment") then
        local parentPart = inst.Parent and inst.Parent:IsA("BasePart") and inst.Parent or inst:FindFirstAncestorWhichIsA("BasePart")
        return parentPart, parentPart
    else
        local parentModel = inst:FindFirstAncestorWhichIsA("Model")
        if parentModel and not isPlayerCharacter(parentModel) then
            local part = parentModel.PrimaryPart or parentModel:FindFirstChildWhichIsA("BasePart", true)
            return parentModel, part
        end
        local parentPart = inst:FindFirstAncestorWhichIsA("BasePart")
        return parentPart, parentPart
    end
end

local function attachMarker(inst, labelText, color)
    local adornee, partForBillboard = resolveMarkerAdornee(inst)
    if not adornee or isPlayerCharacter(adornee) then
        return false
    end

    local existing = ActiveMarkers[adornee]
    if existing and existing.Highlight and existing.Highlight.Parent and existing.Label == labelText then
        return true
    end

    clearMarker(adornee)

    if countMap(ActiveMarkers) >= CONFIG.HighlightMaxActive then
        local oldestKey = next(ActiveMarkers)
        if oldestKey then
            clearMarker(oldestKey)
        end
    end

    local resolvedColor = color or CATEGORY_COLORS.Default

    local okHl, hl = pcall(function()
        local h = Instance.new("Highlight")
        h.Name = "FTA_Hub_Highlight"
        h.Adornee = adornee
        h.FillColor = resolvedColor
        h.OutlineColor = Color3.new(1, 1, 1)
        h.FillTransparency = 0.45
        h.OutlineTransparency = 0
        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        h.Parent = adornee
        return h
    end)
    if not okHl or not hl then
        return false
    end

    local bb = nil
    if partForBillboard then
        pcall(function()
            local b = Instance.new("BillboardGui")
            b.Name = "FTA_Hub_Billboard"
            b.Adornee = partForBillboard
            b.Size = UDim2.new(0, 220, 0, 28)
            b.StudsOffset = Vector3.new(0, 2.8, 0)
            b.AlwaysOnTop = true
            b.Parent = partForBillboard

            local txt = Instance.new("TextLabel")
            txt.Size = UDim2.fromScale(1, 1)
            txt.BackgroundColor3 = Color3.fromRGB(16, 19, 28)
            txt.BackgroundTransparency = 0.15
            txt.TextColor3 = resolvedColor
            txt.Font = Enum.Font.GothamBold
            txt.TextSize = 12
            txt.TextTruncate = Enum.TextTruncate.AtEnd
            txt.Text = " " .. tostring(labelText or adornee.Name) .. " "
            txt.Parent = b

            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(0, 6)
            corner.Parent = txt

            local stroke = Instance.new("UIStroke")
            stroke.Color = resolvedColor
            stroke.Thickness = 1
            stroke.Transparency = 0.35
            stroke.Parent = txt

            bb = b
        end)
    end

    ActiveMarkers[adornee] = {
        Highlight = hl,
        Billboard = bb,
        Color = resolvedColor,
        Label = labelText,
    }
    return true
end

-- ============================================================================
-- 5. HINT PAYLOAD PARSER & TELEMETRY
-- ============================================================================
local function lookupCodex(query)
    local q = trim(query)
    if q == "" then
        return nil
    end
    if CodexById[q] then
        return CodexById[q]
    end
    local lower = string.lower(q)
    if CodexByNameLower[lower] then
        return CodexByNameLower[lower]
    end
    for _, entry in ipairs(ANOMALY_DB) do
        if string.find(string.lower(entry.Name), lower, 1, true)
            or string.find(string.lower(entry.Id), lower, 1, true) then
            return entry
        end
    end
    return nil
end

local function parseHintPayload(message, duration)
    local msg = tostring(message or "")
    local normalized = string.gsub(msg, "\r\n", "\n")

    local anomalyName, rewardCoins = string.match(
        normalized,
        "NEW%s+ANOMALY%s+DISCOVERED%s*\n%s*(.-)%s+%+%s*(%d+)%s*coins?"
    )
    if anomalyName then
        local cleanName = trim(anomalyName)
        local codexEntry = lookupCodex(cleanName)
        return {
            Category = "HIT_DISCOVERY",
            AnomalyName = cleanName,
            CodexId = codexEntry and codexEntry.Id or nil,
            CodexCategory = codexEntry and codexEntry.Category or nil,
            RewardCoins = tonumber(rewardCoins) or 0,
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    if string.find(string.lower(msg), "missed%.%s*reloading") then
        return {
            Category = "MISS_RELOAD",
            Reason = "Missed / Reloading",
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    local wrongPlayer = string.match(msg, "^(.-)%s+picked%s+the%s+wrong%s+passenger")
    if wrongPlayer then
        return {
            Category = "MISS_WRONG_TARGET",
            TargetPlayer = trim(wrongPlayer),
            Duration = tonumber(duration) or 0,
            RawMessage = msg,
        }
    end

    return {
        Category = "OTHER",
        Duration = tonumber(duration) or 0,
        RawMessage = msg,
    }
end

local function parseHintPayloadSafe(message, duration)
    local ok, res = pcall(parseHintPayload, message, duration)
    if ok and type(res) == "table" then
        return res
    end
    return {
        Category = "OTHER",
        Duration = tonumber(duration) or 0,
        RawMessage = tostring(message or ""),
    }
end

local UI = {
    RefreshMonitor = function() end,
    RefreshCodex = function() end,
    RefreshTelemetry = function() end,
    SetStatus = function(_msg) end,
    ShowAlert = function(_msg) end,
}

local function scheduleMonitorRefresh()
    if State.Unloaded or State.MonitorRefreshPending then
        return
    end
    State.MonitorRefreshPending = true
    task.defer(function()
        State.MonitorRefreshPending = false
        if not State.Unloaded then
            pcall(UI.RefreshMonitor)
        end
    end)
end

local function recordHintParsed(parsed, sourceTag)
    local stamp = os.clock() - State.StartedAt
    if parsed.Category == "HIT_DISCOVERY" then
        Session.Hits += 1
        Session.TotalCoinsParsed += parsed.RewardCoins
        local key = parsed.CodexId or parsed.AnomalyName
        Session.Discovered[key] = (Session.Discovered[key] or 0) + 1
        pcall(UI.ShowAlert, string.format("DISCOVERED: %s (+%d coins)", parsed.AnomalyName, parsed.RewardCoins))
    elseif parsed.Category == "MISS_RELOAD" or parsed.Category == "MISS_WRONG_TARGET" then
        Session.Misses += 1
        if parsed.TargetPlayer then
            Session.WrongTargets[parsed.TargetPlayer] = (Session.WrongTargets[parsed.TargetPlayer] or 0) + 1
        end
    end

    table.insert(Session.HintLogs, 1, {
        Time = math.floor(stamp * 10) / 10,
        Source = sourceTag,
        Category = parsed.Category,
        RawMessage = parsed.RawMessage,
        CodexId = parsed.CodexId,
        RewardCoins = parsed.RewardCoins,
    })
    if #Session.HintLogs > 80 then
        table.remove(Session.HintLogs)
    end

    pcall(UI.RefreshCodex)
    pcall(UI.RefreshTelemetry)
end

-- ============================================================================
-- 6. LIVE SIGNAL REGISTRY (STRICT ANOMALY-ONLY GLOW)
-- ============================================================================
local function upsertSignal(key, record)
    if State.Unloaded then
        return
    end
    ActiveSignals[key] = record

    if record.Confirmed then
        if not NotifiedSignalKeys[key] then
            NotifiedSignalKeys[key] = true
            pcall(UI.ShowAlert, string.format("ANOMALY: %s (%s)", record.Title, record.Source))
        end
        if CONFIG.AutoHighlight and record.AutoGlow and record.Target and record.Target.Parent then
            attachMarker(record.Target, record.Label, record.Color)
        end
    elseif record.Target then
        local adornee = resolveMarkerAdornee(record.Target)
        if adornee then
            clearMarker(adornee)
        end
    end
    scheduleMonitorRefresh()
end

local function removeSignal(key)
    local existing = ActiveSignals[key]
    if existing then
        if existing.Target then
            local adornee = resolveMarkerAdornee(existing.Target)
            if adornee then
                clearMarker(adornee)
            end
        end
        ActiveSignals[key] = nil
        NotifiedSignalKeys[key] = nil
        scheduleMonitorRefresh()
    end
end

local function syncAllAutoHighlights()
    clearAllMarkers()
    if not CONFIG.AutoHighlight then
        return
    end
    for _, sig in pairs(ActiveSignals) do
        if sig.Confirmed and sig.AutoGlow and sig.Target and sig.Target.Parent then
            attachMarker(sig.Target, sig.Label, sig.Color)
        end
    end
end

local function resolveExplicitAnomalyId(inst)
    if not inst or isPlayerCharacter(inst) then
        return nil
    end

    local isAnomalyAttr = inst:GetAttribute("IsAnomaly")
    local anomalyAttr = inst:GetAttribute("Anomaly")
    local anomalyIdAttr = inst:GetAttribute("AnomalyId")

    if type(anomalyIdAttr) == "string" and anomalyIdAttr ~= "" then
        local lower = string.lower(trim(anomalyIdAttr))
        if lower ~= "none" and lower ~= "false" and lower ~= "normal" then
            local codex = lookupCodex(anomalyIdAttr)
            return codex and codex.Id or anomalyIdAttr
        end
    end

    if type(anomalyAttr) == "string" and anomalyAttr ~= "" then
        local lower = string.lower(trim(anomalyAttr))
        if lower ~= "none" and lower ~= "false" and lower ~= "normal" then
            local codex = lookupCodex(anomalyAttr)
            return codex and codex.Id or anomalyAttr
        end
    end

    if isAnomalyAttr == true or anomalyAttr == true then
        local codex = lookupCodex(inst.Name)
        return codex and codex.Id or inst.Name
    end

    for _, tag in ipairs(CollectionService:GetTags(inst)) do
        if CodexById[tag] then
            return tag
        elseif string.lower(tag) == "anomaly" then
            local codex = lookupCodex(inst.Name)
            return codex and codex.Id or "Anomaly"
        end
    end

    return nil
end

-- Sensor A: Notebook.NameWrite (from anomalyplay)
local BoundNotebooks = setmetatable({}, { __mode = "k" })

local function evaluateNotebook(notebook)
    local key = getInstanceKey("Notebook", notebook)
    if notebook.Parent and notebook:GetAttribute("NameWrite") then
        local codex = CodexById["NameNotebook"]
        upsertSignal(key, {
            Key = key,
            Confirmed = true,
            Source = "Runs.Notebook.NameWrite",
            CodexId = "NameNotebook",
            Title = codex and codex.Name or "Familiar Handwriting",
            Category = codex and codex.Category or "Supernatural",
            Detail = codex and codex.Tip or "Read what they're writing.",
            Label = "[NameNotebook] Familiar Handwriting",
            Color = CATEGORY_COLORS.Supernatural,
            Target = notebook,
            AutoGlow = true,
        })
    else
        removeSignal(key)
    end
end

local function bindNotebook(inst)
    if State.Unloaded or BoundNotebooks[inst] then
        return
    end
    if inst.Name == "Notebook" and inst:IsA("Model") then
        BoundNotebooks[inst] = true
        evaluateNotebook(inst)
        trackConnection(inst:GetAttributeChangedSignal("NameWrite"):Connect(function()
            evaluateNotebook(inst)
        end))
        trackConnection(inst.AncestryChanged:Connect(function(_, parent)
            if not parent then
                removeSignal(getInstanceKey("Notebook", inst))
            end
        end))
    end
end

-- Sensor B: CollectionService "LiveFeed" (from anomalyplay)
local function bindLiveFeedPart(inst)
    if State.Unloaded or not inst or not inst.Parent then
        return
    end
    local key = getInstanceKey("LiveFeed", inst)
    local codex = CodexById["LiveFeed"]
    upsertSignal(key, {
        Key = key,
        Confirmed = true,
        Source = "Tag:LiveFeed",
        CodexId = "LiveFeed",
        Title = codex and codex.Name or "Live Feed",
        Category = codex and codex.Category or "Supernatural",
        Detail = codex and codex.Tip or "Peek at the phones. Who's filming you?",
        Label = "[LiveFeed] Phone Screen",
        Color = CATEGORY_COLORS.Supernatural,
        Target = inst,
        AutoGlow = true,
    })
end

-- Sensor C: CollectionService "NearSound" (shared audio tag — NEVER auto-glows unless confirmed anomaly)
local BoundNearSounds = setmetatable({}, { __mode = "k" })

local function evaluateNearSound(sound)
    if State.Unloaded then
        return
    end
    local key = getInstanceKey("NearSound", sound)
    if not sound.Parent then
        removeSignal(key)
        return
    end

    local ancestorModel = sound:FindFirstAncestorWhichIsA("Model")
    local confirmedId = resolveExplicitAnomalyId(sound) or (ancestorModel and resolveExplicitAnomalyId(ancestorModel))

    if confirmedId then
        local codex = CodexById[confirmedId]
        local targetInst = ancestorModel or sound.Parent
        local cat = codex and codex.Category or "Supernatural"
        upsertSignal(key, {
            Key = key,
            Confirmed = true,
            Source = "NearSound+Anomaly",
            CodexId = codex and codex.Id or confirmedId,
            Title = codex and codex.Name or sound.Name,
            Category = cat,
            Detail = codex and codex.Tip or ("Sound: " .. sound.Name),
            Label = string.format("[%s] %s", codex and codex.Id or confirmedId, codex and codex.Name or sound.Name),
            Color = CATEGORY_COLORS[cat] or CATEGORY_COLORS.Default,
            Target = targetInst,
            AutoGlow = true,
        })
        return
    end

    upsertSignal(key, {
        Key = key,
        Confirmed = false,
        Source = "AudioOnly:NearSound",
        CodexId = nil,
        Title = "Audio: " .. sound.Name,
        Category = "Sensor",
        Detail = string.format("Playing: %s (Not confirmed anomaly)", tostring(sound.IsPlaying)),
        Label = "[Audio] " .. sound.Name,
        Color = CATEGORY_COLORS.Sensor,
        Target = sound.Parent,
        AutoGlow = false,
    })
end

local function bindNearSound(sound)
    if State.Unloaded or not sound:IsA("Sound") or BoundNearSounds[sound] then
        return
    end
    BoundNearSounds[sound] = true
    evaluateNearSound(sound)
    trackConnection(sound:GetPropertyChangedSignal("IsPlaying"):Connect(function()
        evaluateNearSound(sound)
    end))
    trackConnection(sound.AncestryChanged:Connect(function(_, parent)
        if not parent then
            removeSignal(getInstanceKey("NearSound", sound))
        end
    end))
end

-- Sensor D: NightmareDust (workspace.NightmareDust.ParticleEmitter)
local function scanNightmareDust(rigs)
    local dust = Workspace:FindFirstChild("NightmareDust")
    local key = "NightmareDust:Workspace"
    if not dust then
        removeSignal(key)
        return
    end

    local emitter = dust:FindFirstChildWhichIsA("ParticleEmitter", true)
    local isEnabled = true
    if emitter then
        isEnabled = emitter.Enabled
    end

    if not isEnabled then
        removeSignal(key)
        return
    end

    local dustPos = resolveWorldPosition(dust)
    local nearestRig, nearestDist = nil, 4.0
    if dustPos and rigs then
        for _, rig in ipairs(rigs) do
            local rp = resolveWorldPosition(rig)
            if rp then
                local d = (rp - dustPos).Magnitude
                if d < nearestDist then
                    nearestDist = d
                    nearestRig = rig
                end
            end
        end
    end

    local canGlowTarget = nil
    if nearestRig then
        canGlowTarget = nearestRig
    elseif dust:IsA("BasePart") and dust.Size.Magnitude <= 12 then
        canGlowTarget = dust
    end

    upsertSignal(key, {
        Key = key,
        Confirmed = true,
        Source = "Workspace.NightmareDust",
        CodexId = "StandDark",
        Title = nearestRig and "Nightmare Anomaly (Dust Target)" or "Nightmare Mode Active",
        Category = "Event",
        Detail = nearestRig
            and string.format("NightmareDust near passenger (%.1fm) — watch StandDark / DarkPose / GlowEyes", nearestDist)
            or "NightmareDust.ParticleEmitter enabled — check StandDark / DarkVisible / GlowEyes / DarkPose",
        Label = "[NIGHTMARE] Anomaly",
        Color = CATEGORY_COLORS.Event,
        Target = canGlowTarget or dust,
        AutoGlow = canGlowTarget ~= nil,
    })
end

-- ============================================================================
-- 7. PASSENGER TEMPLATE FINGERPRINT (ReplicatedStorage.Preload.Passenger.Passenger)
-- ============================================================================
local TemplateProfile = nil

local function getEffectivePartSize(part)
    local sz = part.Size
    local mesh = part:FindFirstChildWhichIsA("SpecialMesh")
    if mesh then
        return Vector3.new(sz.X * mesh.Scale.X, sz.Y * mesh.Scale.Y, sz.Z * mesh.Scale.Z)
    end
    return sz
end

local function buildTemplateProfile()
    if TemplateProfile then
        return TemplateProfile
    end
    local preload = ReplicatedStorage:FindFirstChild("Preload")
    local passengerFolder = preload and preload:FindFirstChild("Passenger")
    local templateModel = passengerFolder and passengerFolder:FindFirstChild("Passenger")
    if not templateModel or not templateModel:IsA("Model") then
        return nil
    end

    local partSet = {}
    local partSizes = {}
    local partTransparencies = {}
    local partCount = 0
    local motorDefaults = {}
    local hasFakeHead = false

    for _, d in ipairs(templateModel:GetDescendants()) do
        if d:IsA("BasePart") then
            partCount += 1
            partSet[d.Name] = true
            partSizes[d.Name] = getEffectivePartSize(d)
            partTransparencies[d.Name] = d.Transparency
            if d.Name == "FakeHead" then
                hasFakeHead = true
            end
        elseif d:IsA("Motor6D") then
            motorDefaults[d.Name] = { C0 = d.C0, C1 = d.C1 }
        end
    end

    TemplateProfile = {
        ModelName = templateModel.Name,
        PartSet = partSet,
        PartSizes = partSizes,
        PartTransparencies = partTransparencies,
        PartCount = partCount,
        MotorDefaults = motorDefaults,
        HasFakeHead = hasFakeHead,
    }
    State.TemplateLoaded = true
    return TemplateProfile
end

-- ============================================================================
-- 8. CAR-SCOPED PASSENGERS & FAKEHEAD OUTLIER DETECTOR
-- ============================================================================
local function resolveScanContainer()
    local runs = Workspace:FindFirstChild("Runs")
    if runs and #runs:GetChildren() > 0 then
        return runs, "Runs"
    end
    for _, name in ipairs({ "Passengers", "NPCs", "CurrentRun", "Car", "Cars", "Train" }) do
        local folder = Workspace:FindFirstChild(name)
        if folder and #folder:GetChildren() > 0 then
            return folder, name
        end
    end
    return runs, "Runs"
end

local function isPassengerRig(model)
    if not model:IsA("Model") or isPlayerCharacter(model) then
        return false
    end

    if model.Parent and model.Parent.Name == "Passengers" then
        return true
    end

    local tmpl = buildTemplateProfile()
    if tmpl then
        if model.Name == tmpl.ModelName then
            return true
        end
        local matchCount = 0
        for _, ch in ipairs(model:GetChildren()) do
            if ch:IsA("BasePart") and tmpl.PartSet[ch.Name] then
                matchCount += 1
                if matchCount >= 4 then
                    return true
                end
            end
        end
    end

    if model:FindFirstChildOfClass("Humanoid") ~= nil then
        return true
    end
    local head = model:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
        if torso and torso:IsA("BasePart") then
            return true
        end
    end
    return false
end

local MAIN_BODY_PART_NAMES = {
    ["Head"] = true,
    ["FakeHead"] = true,
    ["Torso"] = true,
    ["UpperTorso"] = true,
    ["LowerTorso"] = true,
    ["Left Arm"] = true,
    ["Right Arm"] = true,
    ["Left Leg"] = true,
    ["Right Leg"] = true,
    ["LeftUpperArm"] = true,
    ["LeftLowerArm"] = true,
    ["LeftHand"] = true,
    ["RightUpperArm"] = true,
    ["RightLowerArm"] = true,
    ["RightHand"] = true,
    ["LeftUpperLeg"] = true,
    ["LeftLowerLeg"] = true,
    ["LeftFoot"] = true,
    ["RightUpperLeg"] = true,
    ["RightLowerLeg"] = true,
    ["RightFoot"] = true,
}

local function measureSideLimbLength(model, sidePrefix)
    local total = 0
    local found = 0
    for _, ch in ipairs(model:GetChildren()) do
        if ch:IsA("BasePart") and string.sub(ch.Name, 1, #sidePrefix) == sidePrefix then
            if string.find(ch.Name, "Arm", 1, true) or string.find(ch.Name, "Hand", 1, true) then
                local s = getEffectivePartSize(ch)
                total += math.max(s.X, s.Y, s.Z)
                found += 1
            end
        end
    end
    return found > 0 and total or nil
end

local function measureSideLegLength(model, sidePrefix)
    local total = 0
    local found = 0
    for _, ch in ipairs(model:GetChildren()) do
        if ch:IsA("BasePart") and string.sub(ch.Name, 1, #sidePrefix) == sidePrefix then
            if string.find(ch.Name, "Leg", 1, true) or string.find(ch.Name, "Foot", 1, true) then
                local s = getEffectivePartSize(ch)
                total += math.max(s.X, s.Y, s.Z)
                found += 1
            end
        end
    end
    return found > 0 and total or nil
end

local function countArmParts(model)
    local n = 0
    for _, ch in ipairs(model:GetChildren()) do
        if ch:IsA("BasePart") and (string.find(ch.Name, "Arm", 1, true) or string.find(ch.Name, "Hand", 1, true)) then
            n += 1
        end
    end
    return n
end

local function countRigEffects(model)
    local emitters, lights = 0, 0
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("ParticleEmitter") and d.Enabled then
            emitters += 1
        elseif (d:IsA("PointLight") or d:IsA("SpotLight")) and d.Enabled then
            lights += 1
        end
    end
    return emitters, lights
end

local function mapMotor6DAnomaly(motorName, posDiff, _angleDeg)
    local low = string.lower(motorName)
    if string.find(low, "neck", 1, true) or string.find(low, "fakehead", 1, true) then
        if posDiff > 0.45 then
            return "LongNeck"
        end
        return "HeadTurn"
    elseif string.find(low, "shoulder", 1, true) then
        return "ArmBend"
    elseif string.find(low, "wrist", 1, true) then
        return "WristSpin"
    elseif string.find(low, "knee", 1, true) then
        return "BackKnees"
    elseif string.find(low, "hip", 1, true) then
        return "Folded"
    end
    if posDiff > 0.55 then
        return "LongNeck"
    end
    return "HeadTurn"
end

local function analyzePassengerGroup(rigs, seats, tmpl, seenRigKeys)
    local headYs, headXs, neckDists, armCounts, emitterCounts, lightCounts = {}, {}, {}, {}, {}, {}
    local rigProfiles = {}
    local seatDots = {}
    local seatOffsets = {}
    local motorC0X, motorC0Y, motorC0Z = {}, {}, {}
    local motorTfPos, motorTfSamples = {}, {}
    local weldC0X, weldC0Y, weldC0Z = {}, {}, {}
    local fakeHeadOffsetsX, fakeHeadOffsetsY, fakeHeadOffsetsZ = {}, {}, {}
    local fakeHeadCount = 0
    local partTransSamples = {} -- [partName] = { numbers }

    for _, rig in ipairs(rigs) do
        local head = rig:FindFirstChild("Head")
        local fakeHead = head and head:FindFirstChild("FakeHead")
        local visualHead = (fakeHead and fakeHead:IsA("BasePart") and fakeHead) or (head and head:IsA("BasePart") and head) or nil
        local torso = rig:FindFirstChild("UpperTorso") or rig:FindFirstChild("Torso")
        local root = rig:FindFirstChild("HumanoidRootPart") or torso

        if fakeHead and fakeHead:IsA("BasePart") then
            fakeHeadCount += 1
            if head and head:IsA("BasePart") then
                local rel = head.CFrame:PointToObjectSpace(fakeHead.Position)
                table.insert(fakeHeadOffsetsX, rel.X)
                table.insert(fakeHeadOffsetsY, rel.Y)
                table.insert(fakeHeadOffsetsZ, rel.Z)
            end
        end

        if visualHead then
            local hSize = getEffectivePartSize(visualHead)
            table.insert(headYs, hSize.Y)
            table.insert(headXs, math.max(hSize.X, hSize.Z))
            if torso and torso:IsA("BasePart") then
                table.insert(neckDists, (visualHead.Position - torso.Position).Magnitude)
            end
        end

        local armsN = countArmParts(rig)
        if armsN > 0 then
            table.insert(armCounts, armsN)
        end

        local emitN, lightN = countRigEffects(rig)
        table.insert(emitterCounts, emitN)
        table.insert(lightCounts, lightN)

        local motors, welds, partMap = {}, {}, {}
        for _, d in ipairs(rig:GetDescendants()) do
            if d:IsA("Motor6D") then
                motors[d.Name] = d
                motorC0X[d.Name] = motorC0X[d.Name] or {}
                motorC0Y[d.Name] = motorC0Y[d.Name] or {}
                motorC0Z[d.Name] = motorC0Z[d.Name] or {}
                table.insert(motorC0X[d.Name], d.C0.Position.X)
                table.insert(motorC0Y[d.Name], d.C0.Position.Y)
                table.insert(motorC0Z[d.Name], d.C0.Position.Z)

                motorTfPos[d.Name] = motorTfPos[d.Name] or {}
                table.insert(motorTfPos[d.Name], d.Transform.Position.Magnitude)
                motorTfSamples[d.Name] = motorTfSamples[d.Name] or {}
                table.insert(motorTfSamples[d.Name], d.Transform)
            elseif d:IsA("Weld") then
                local wKey = (d.Parent and d.Parent.Name or "") .. "." .. d.Name
                welds[wKey] = d
                weldC0X[wKey] = weldC0X[wKey] or {}
                weldC0Y[wKey] = weldC0Y[wKey] or {}
                weldC0Z[wKey] = weldC0Z[wKey] or {}
                table.insert(weldC0X[wKey], d.C0.Position.X)
                table.insert(weldC0Y[wKey], d.C0.Position.Y)
                table.insert(weldC0Z[wKey], d.C0.Position.Z)
            elseif d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Accessory") then
                partMap[d.Name] = d
                partTransSamples[d.Name] = partTransSamples[d.Name] or {}
                table.insert(partTransSamples[d.Name], d.Transparency)
            end
        end

        local nearestSeat, nearestDist = nil, 2.2
        if root and root:IsA("BasePart") then
            for _, s in ipairs(seats) do
                local dx = root.Position.X - s.Position.X
                local dz = root.Position.Z - s.Position.Z
                local xz = math.sqrt(dx * dx + dz * dz)
                local dy = root.Position.Y - s.Position.Y
                if xz < nearestDist and dy > -1.0 and dy < 4.0 then
                    nearestDist = xz
                    nearestSeat = s
                end
            end
        end

        local seatDot, seatDy = nil, nil
        if nearestSeat and torso and torso:IsA("BasePart") and root and root:IsA("BasePart") then
            seatDot = torso.CFrame.LookVector:Dot(nearestSeat.CFrame.LookVector)
            seatDy = root.Position.Y - nearestSeat.Position.Y
            table.insert(seatDots, seatDot)
            table.insert(seatOffsets, seatDy)
        end

        rigProfiles[rig] = {
            Head = head,
            FakeHead = (fakeHead and fakeHead:IsA("BasePart")) and fakeHead or nil,
            VisualHead = visualHead,
            Torso = torso,
            Root = root,
            ArmsCount = armsN,
            Emitters = emitN,
            Lights = lightN,
            Motors = motors,
            Welds = welds,
            PartMap = partMap,
            NearestSeat = nearestSeat,
            SeatDot = seatDot,
            SeatDy = seatDy,
        }
    end

    local medHeadY = median(headYs)
    local medHeadX = median(headXs)
    local medNeck = median(neckDists)
    local medArms = median(armCounts)
    local medSeatDy = median(seatOffsets)
    local medEmitters = median(emitterCounts) or 0
    local medLights = median(lightCounts) or 0

    local medPartTrans = {}
    for pName, list in pairs(partTransSamples) do
        medPartTrans[pName] = median(list)
    end

    local medFakeHeadOffset = nil
    if #fakeHeadOffsetsX >= 3 then
        medFakeHeadOffset = Vector3.new(median(fakeHeadOffsetsX), median(fakeHeadOffsetsY), median(fakeHeadOffsetsZ))
    end

    local medMotorPos = {}
    for mName, xs in pairs(motorC0X) do
        if #xs >= 3 then
            medMotorPos[mName] = Vector3.new(median(xs), median(motorC0Y[mName]), median(motorC0Z[mName]))
        end
    end

    local medWeldPos = {}
    for wKey, xs in pairs(weldC0X) do
        if #xs >= 3 then
            medWeldPos[wKey] = Vector3.new(median(xs), median(weldC0Y[wKey]), median(weldC0Z[wKey]))
        end
    end

    local medMotorTfMag = {}
    for mName, mags in pairs(motorTfPos) do
        if #mags >= 3 then
            medMotorTfMag[mName] = median(mags)
        end
    end

    local consensusTf = {}
    for mName, list in pairs(motorTfSamples) do
        if #list >= 3 then
            local bestRef, bestMatches = nil, 0
            for i = 1, #list do
                local matches = 0
                for j = 1, #list do
                    if cframeAngleDeg(list[i], list[j]) <= 35 then
                        matches += 1
                    end
                end
                if matches > bestMatches then
                    bestMatches = matches
                    bestRef = list[i]
                end
            end
            if bestRef and bestMatches >= math.ceil(#list * 0.65) then
                consensusTf[mName] = bestRef
            end
        end
    end

    local posSeatCount, negSeatCount = 0, 0
    for _, d in ipairs(seatDots) do
        if d > 0.35 then
            posSeatCount += 1
        elseif d < -0.35 then
            negSeatCount += 1
        end
    end
    local majoritySeatSign = nil
    if #seatDots >= 3 then
        if posSeatCount >= negSeatCount * 2 and posSeatCount >= 2 then
            majoritySeatSign = 1
        elseif negSeatCount >= posSeatCount * 2 and negSeatCount >= 2 then
            majoritySeatSign = -1
        end
    end

    for _, rig in ipairs(rigs) do
        local prof = rigProfiles[rig]
        local detectedId = nil
        local detectedReason = nil

        -- 1. Rare Head.FakeHead (present only on 1 or <30% of passengers in the car)
        if prof.FakeHead and #rigs >= 3 and fakeHeadCount <= math.max(1, math.floor(#rigs * 0.25)) then
            detectedId = "Smile"
            detectedReason = string.format("Rare Head.FakeHead (%d/%d in car)", fakeHeadCount, #rigs)
        end

        -- 2. Translucent body part check (compares against car median + template, so always-invisible Head=1 won't false-trigger)
        if not detectedId then
            for pName, part in pairs(prof.PartMap) do
                if MAIN_BODY_PART_NAMES[pName] or (tmpl and tmpl.PartSet[pName]) then
                    local baseTrans = medPartTrans[pName] or (tmpl and tmpl.PartTransparencies[pName]) or 0
                    if baseTrans < 0.1 and part.Transparency >= 0.18 and part.Transparency <= 0.85 then
                        detectedId = "Translucent"
                        detectedReason = string.format("%s Transparency=%.2f (med=%.2f)", pName, part.Transparency, baseTrans)
                        break
                    end
                end
            end
        end

        -- 3. FakeHead relative offset outlier (FaceSlide / NeckJut / LongNeck)
        if not detectedId and prof.FakeHead and prof.Head and prof.Head:IsA("BasePart") and medFakeHeadOffset then
            local rel = prof.Head.CFrame:PointToObjectSpace(prof.FakeHead.Position)
            local diff = (rel - medFakeHeadOffset).Magnitude
            if diff > 0.35 then
                detectedId = "FaceSlide"
                detectedReason = string.format("FakeHead offset=%.2f from Head", diff)
            end
        end

        -- 4. ThirdArm check
        if not detectedId and medArms and #rigs >= 3 and prof.ArmsCount >= (medArms + 1) then
            detectedId = "ThirdArm"
            detectedReason = string.format("Arm parts=%d (car median=%d)", prof.ArmsCount, medArms)
        end

        -- 5. Asymmetric arm/leg length
        if not detectedId then
            local lArm = measureSideLimbLength(rig, "Left")
            local rArm = measureSideLimbLength(rig, "Right")
            local lLeg = measureSideLegLength(rig, "Left")
            local rLeg = measureSideLegLength(rig, "Right")
            if lArm and rArm and math.abs(lArm - rArm) > 0.5 then
                if lLeg and rLeg and math.abs(lLeg - rLeg) > 0.5 then
                    detectedId = "LongLimbs"
                    detectedReason = "Asymmetric arm & leg length"
                else
                    detectedId = "LongArm"
                    detectedReason = string.format("Arm diff=%.2f", math.abs(lArm - rArm))
                end
            end
        end

        -- 6. VisualHead (FakeHead or Head) size outliers (TallHead / BalloonHead)
        if not detectedId and prof.VisualHead then
            local tmplHeadSize = tmpl and (tmpl.PartSizes.FakeHead or tmpl.PartSizes.Head)
            local refY = medHeadY or (tmplHeadSize and tmplHeadSize.Y)
            local refX = medHeadX or (tmplHeadSize and math.max(tmplHeadSize.X, tmplHeadSize.Z))
            if (#rigs >= 3 or tmpl) and refY and refX then
                local hSize = getEffectivePartSize(prof.VisualHead)
                if hSize.Y > refY * 1.38 and math.max(hSize.X, hSize.Z) <= refX * 1.25 then
                    detectedId = "TallHead"
                    detectedReason = string.format("Head Y=%.2f (ref=%.2f)", hSize.Y, refY)
                elseif math.max(hSize.X, hSize.Z) > refX * 1.38 then
                    detectedId = "BalloonHead"
                    detectedReason = string.format("Head W=%.2f (ref=%.2f)", math.max(hSize.X, hSize.Z), refX)
                end
            end
        end

        -- 7. Motor6D C0 & Transform + Weld C0 deviations
        if not detectedId then
            for mName, motor in pairs(prof.Motors) do
                local refPos = medMotorPos[mName]
                local tmplMotor = tmpl and tmpl.MotorDefaults[mName]
                local posDiff = 0
                if refPos then
                    posDiff = (motor.C0.Position - refPos).Magnitude
                elseif tmplMotor then
                    posDiff = (motor.C0.Position - tmplMotor.C0.Position).Magnitude
                end
                local angDiff = 0
                if tmplMotor and #rigs < 3 then
                    angDiff = cframeAngleDeg(motor.C0, tmplMotor.C0)
                end
                if posDiff > 0.45 or angDiff > 70 then
                    detectedId = mapMotor6DAnomaly(mName, posDiff, angDiff)
                    detectedReason = string.format("Motor %s C0 offset=%.2f ang=%.0f°", mName, posDiff, angDiff)
                    break
                end

                local tfDiffPos = medMotorTfMag[mName] and math.abs(motor.Transform.Position.Magnitude - medMotorTfMag[mName]) or 0
                local tfRef = consensusTf[mName]
                local tfDiffAng = tfRef and cframeAngleDeg(motor.Transform, tfRef) or 0
                if tfDiffPos > 0.55 or tfDiffAng > 95 then
                    detectedId = mapMotor6DAnomaly(mName, tfDiffPos, tfDiffAng)
                    detectedReason = string.format("Motor %s pose offset=%.2f ang=%.0f°", mName, tfDiffPos, tfDiffAng)
                    break
                end
            end
        end

        if not detectedId then
            for wKey, weld in pairs(prof.Welds) do
                local refPos = medWeldPos[wKey]
                if refPos then
                    local posDiff = (weld.C0.Position - refPos).Magnitude
                    if posDiff > 0.4 then
                        detectedId = mapMotor6DAnomaly(wKey, posDiff, 0)
                        detectedReason = string.format("Weld %s C0 offset=%.2f", wKey, posDiff)
                        break
                    end
                end
            end
        end

        -- 8. LongNeck (VisualHead-Torso distance outlier)
        if not detectedId and #rigs >= 3 and prof.VisualHead and prof.Torso and medNeck then
            local neckDist = (prof.VisualHead.Position - prof.Torso.Position).Magnitude
            if neckDist > medNeck + 0.7 then
                detectedId = "LongNeck"
                detectedReason = string.format("Neck gap=%.2f (med=%.2f)", neckDist, medNeck)
            end
        end

        -- 9. Extreme HeadTurn / CeilingBend on VisualHead
        if not detectedId and prof.VisualHead and prof.Torso and prof.Torso.CFrame.UpVector.Y > 0.65 then
            local hLook = prof.VisualHead.CFrame.LookVector
            local tLook = prof.Torso.CFrame.LookVector
            local dot = hLook:Dot(tLook)
            if hLook.Y > 0.88 then
                detectedId = "CeilingBend"
                detectedReason = string.format("Head pitch up=%.2f", hLook.Y)
            elseif dot < -0.35 then
                detectedId = "HeadTurn"
                detectedReason = string.format("Head twisted backwards (dot=%.2f)", dot)
            end
        end

        -- 10. Backwards on seat
        if not detectedId and majoritySeatSign and prof.SeatDot then
            if (majoritySeatSign == 1 and prof.SeatDot < -0.45)
                or (majoritySeatSign == -1 and prof.SeatDot > 0.45) then
                detectedId = "Backwards"
                detectedReason = "Facing opposite to seat majority"
            end
        end

        -- 11. Hover above seat
        if not detectedId and #seatOffsets >= 3 and prof.SeatDy and medSeatDy then
            if prof.SeatDy > medSeatDy + 0.85 then
                detectedId = "Hover"
                detectedReason = string.format("Floating +%.2fm above seat", prof.SeatDy - medSeatDy)
            end
        end

        -- 12. ParticleEmitter / Light outlier
        if not detectedId and #rigs >= 3 and medEmitters == 0 and prof.Emitters > 0 then
            detectedId = "SoulLeak"
            detectedReason = string.format("Unexpected ParticleEmitter (%d)", prof.Emitters)
        elseif not detectedId and #rigs >= 3 and medLights == 0 and prof.Lights > 0 then
            detectedId = "GlowEyes"
            detectedReason = string.format("Unexpected Light (%d)", prof.Lights)
        end

        if detectedId then
            local key = getInstanceKey("RigOutlier", rig)
            seenRigKeys[key] = true
            local codex = CodexById[detectedId]
            local title = codex and codex.Name or detectedId
            local cat = codex and codex.Category or "Distorted Limb"
            upsertSignal(key, {
                Key = key,
                Confirmed = true,
                Source = "RigScan:" .. detectedId,
                CodexId = detectedId,
                Title = title,
                Category = cat,
                Detail = detectedReason or (codex and codex.Tip or ""),
                Label = string.format("[%s] %s", detectedId, title),
                Color = CATEGORY_COLORS[cat] or CATEGORY_COLORS.Default,
                Target = rig,
                AutoGlow = true,
            })
        end
    end
end

local function scanRunsForAnomalies()
    if State.Unloaded then
        return
    end

    local tmpl = buildTemplateProfile()
    local scanContainer, containerName = resolveScanContainer()
    State.ScanRootName = containerName
    State.CurrentRunsCount = scanContainer and #scanContainer:GetChildren() or 0

    local seenRigKeys = {}
    local allRigs = {}
    local groupsByCar = {} -- [carRootOrContainer] = { Rigs = {}, Seats = {} }

    local function getCarGroup(inst)
        local passFolder = inst.Parent
        local carRoot = (passFolder and passFolder.Name == "Passengers" and passFolder.Parent) or scanContainer or Workspace
        if not groupsByCar[carRoot] then
            groupsByCar[carRoot] = { Rigs = {}, Seats = {} }
        end
        return groupsByCar[carRoot]
    end

    if scanContainer then
        for _, desc in ipairs(scanContainer:GetDescendants()) do
            if desc:IsA("Model") then
                if desc.Name == "Notebook" then
                    bindNotebook(desc)
                end

                local explicitId = resolveExplicitAnomalyId(desc)
                if explicitId then
                    local key = getInstanceKey("ModelAttr", desc)
                    seenRigKeys[key] = true
                    local codex = CodexById[explicitId]
                    local title = codex and codex.Name or desc.Name
                    local cat = codex and codex.Category or "Supernatural"
                    upsertSignal(key, {
                        Key = key,
                        Confirmed = true,
                        Source = "Attribute/Tag",
                        CodexId = codex and codex.Id or nil,
                        Title = title,
                        Category = cat,
                        Detail = codex and codex.Tip or ("Model: " .. desc.Name),
                        Label = string.format("[%s] %s", codex and codex.Id or "Anomaly", title),
                        Color = CATEGORY_COLORS[cat] or CATEGORY_COLORS.Default,
                        Target = desc,
                        AutoGlow = true,
                    })
                end

                if isPassengerRig(desc) then
                    table.insert(allRigs, desc)
                    table.insert(getCarGroup(desc).Rigs, desc)
                end
            elseif desc:IsA("Seat") or desc:IsA("VehicleSeat") then
                -- Assign seat to its ancestor car if that car has a Passengers folder, else scanContainer
                local carCursor = desc.Parent
                local assigned = false
                while carCursor and carCursor ~= scanContainer do
                    if carCursor:FindFirstChild("Passengers") then
                        groupsByCar[carCursor] = groupsByCar[carCursor] or { Rigs = {}, Seats = {} }
                        table.insert(groupsByCar[carCursor].Seats, desc)
                        assigned = true
                        break
                    end
                    carCursor = carCursor.Parent
                end
                if not assigned then
                    groupsByCar[scanContainer] = groupsByCar[scanContainer] or { Rigs = {}, Seats = {} }
                    table.insert(groupsByCar[scanContainer].Seats, desc)
                end
            end
        end
    end

    if #allRigs == 0 then
        for _, child in ipairs(Workspace:GetChildren()) do
            if child:IsA("Model") and isPassengerRig(child) then
                table.insert(allRigs, child)
                groupsByCar[Workspace] = groupsByCar[Workspace] or { Rigs = {}, Seats = {} }
                table.insert(groupsByCar[Workspace].Rigs, child)
            elseif child:IsA("Seat") or child:IsA("VehicleSeat") then
                groupsByCar[Workspace] = groupsByCar[Workspace] or { Rigs = {}, Seats = {} }
                table.insert(groupsByCar[Workspace].Seats, child)
            end
        end
    end

    State.PassengersScanned = #allRigs

    pcall(scanNightmareDust, allRigs)

    if CONFIG.EnableRigOutlierChecks and #allRigs > 0 then
        for _, group in pairs(groupsByCar) do
            if #group.Rigs > 0 then
                analyzePassengerGroup(group.Rigs, group.Seats, tmpl, seenRigKeys)
            end
        end
    end

    for key, sig in pairs(ActiveSignals) do
        if (string.sub(key, 1, 10) == "ModelAttr:" or string.sub(key, 1, 11) == "RigOutlier:") and not seenRigKeys[key] then
            removeSignal(key)
        elseif not sig.Target or not sig.Target.Parent then
            removeSignal(key)
        end
    end
end

local function rescanWorld()
    for _, inst in ipairs(CollectionService:GetTagged("LiveFeed")) do
        bindLiveFeedPart(inst)
    end
    for _, inst in ipairs(CollectionService:GetTagged("NearSound")) do
        bindNearSound(inst)
    end
    pcall(scanRunsForAnomalies)
    syncAllAutoHighlights()
    scheduleMonitorRefresh()
    return {
        RunsCount = State.CurrentRunsCount,
        PassengersScanned = State.PassengersScanned,
        TemplateLoaded = State.TemplateLoaded,
        ConfirmedSignals = countConfirmedSignals(),
        MarkersCount = countMap(ActiveMarkers),
    }
end

-- ============================================================================
-- 9. HOOK WORKSPACE.RUNS, COLLECTIONSERVICE & REMOTES.HINT
-- ============================================================================
local function initSensors()
    buildTemplateProfile()

    for _, inst in ipairs(CollectionService:GetTagged("LiveFeed")) do
        bindLiveFeedPart(inst)
    end
    trackConnection(CollectionService:GetInstanceAddedSignal("LiveFeed"):Connect(bindLiveFeedPart))
    trackConnection(CollectionService:GetInstanceRemovedSignal("LiveFeed"):Connect(function(inst)
        removeSignal(getInstanceKey("LiveFeed", inst))
    end))

    for _, inst in ipairs(CollectionService:GetTagged("NearSound")) do
        bindNearSound(inst)
    end
    trackConnection(CollectionService:GetInstanceAddedSignal("NearSound"):Connect(bindNearSound))
    trackConnection(CollectionService:GetInstanceRemovedSignal("NearSound"):Connect(function(inst)
        removeSignal(getInstanceKey("NearSound", inst))
    end))

    trackConnection(Workspace.ChildAdded:Connect(function(ch)
        if ch.Name == "NightmareDust" then
            task.defer(rescanWorld)
        end
    end))
    trackConnection(Workspace.ChildRemoved:Connect(function(ch)
        if ch.Name == "NightmareDust" then
            removeSignal("NightmareDust:Workspace")
        end
    end))

    task.spawn(function()
        local runs = Workspace:FindFirstChild("Runs") or Workspace:WaitForChild("Runs", CONFIG.WaitTimeout)
        if State.Unloaded then
            return
        end
        if not runs then
            State.LastRunEvent = "Runs not found (using fallback)"
            rescanWorld()
            trackConnection(Workspace.ChildAdded:Connect(function(ch)
                if ch.Name == "Runs" then
                    State.LastRunEvent = "workspace.Runs detected"
                    task.delay(0.25, rescanWorld)
                end
            end))
            return
        end

        State.CurrentRunsCount = #runs:GetChildren()
        State.LastRunEvent = string.format("Connected to Runs (%d active)", State.CurrentRunsCount)

        trackConnection(runs.DescendantAdded:Connect(function(desc)
            if desc.Name == "Notebook" and desc:IsA("Model") then
                bindNotebook(desc)
            end
        end))

        trackConnection(runs.ChildAdded:Connect(function(child)
            State.CurrentRunsCount = #runs:GetChildren()
            State.LastRunEvent = "Run entered: " .. child.Name
            task.delay(0.4, function()
                if not State.Unloaded then
                    rescanWorld()
                end
            end)
        end))

        trackConnection(runs.ChildRemoved:Connect(function(child)
            State.CurrentRunsCount = #runs:GetChildren()
            State.LastRunEvent = "Run cleared: " .. child.Name
            rescanWorld()
        end))

        rescanWorld()
    end)

    task.spawn(function()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", CONFIG.WaitTimeout)
        local hint = remotes and (remotes:FindFirstChild("Hint") or remotes:WaitForChild("Hint", CONFIG.WaitTimeout))
        if State.Unloaded or not hint or not hint:IsA("RemoteEvent") then
            return
        end

        trackConnection(hint.OnClientEvent:Connect(function(message, duration)
            local dedupeKey = tostring(message) .. "|" .. tostring(duration)
            local now = os.clock()
            if dedupeKey == State.LastDedupeKey and (now - State.LastDedupeClock) < CONFIG.DedupeWindow then
                return
            end
            State.LastDedupeKey = dedupeKey
            State.LastDedupeClock = now

            local parsed = parseHintPayloadSafe(message, duration)
            recordHintParsed(parsed, "LiveServerEvent")
        end))
    end)
end

-- ============================================================================
-- 10. LOCAL TEST HELPERS, DIAGNOSTIC DUMP & EXPORT
-- ============================================================================
local function replayLocalHint(presetKey)
    if (os.clock() - State.LastFireClock) < CONFIG.ReplayCooldown then
        return false, "Cooldown active"
    end
    State.LastFireClock = os.clock()

    local presets = {
        Hit = { "NEW ANOMALY DISCOVERED\nThe Twitcher   +25 coins", 4 },
        Miss = { "Missed. Reloading...", 2.5 },
        Wrong = { (LocalPlayer and LocalPlayer.Name or "Player") .. " picked the wrong passenger.", 3 },
    }
    local p = presets[presetKey]
    if not p then
        return false, "Unknown preset"
    end

    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    local hint = remotes and remotes:FindFirstChild("Hint")
    if not hint or not hint:IsA("RemoteEvent") then
        return false, "Remotes.Hint not found"
    end

    local fired = false
    if type(firesignal) == "function" then
        fired = pcall(firesignal, hint.OnClientEvent, p[1], p[2])
    end
    if not fired and type(getconnections) == "function" then
        local ok, conns = pcall(getconnections, hint.OnClientEvent)
        if ok and type(conns) == "table" then
            for _, conn in ipairs(conns) do
                if type(conn.Function) == "function" then
                    pcall(conn.Function, p[1], p[2])
                    fired = true
                end
            end
        end
    end

    return fired, fired and "Local hint dispatched" or "Executor lacks firesignal/getconnections"
end

local function formatAttrsAndTags(inst)
    local attrs = {}
    for k, v in pairs(inst:GetAttributes()) do
        table.insert(attrs, k .. "=" .. tostring(v))
    end
    local tags = CollectionService:GetTags(inst)
    local parts = {}
    if #attrs > 0 then
        table.insert(parts, "Attrs={" .. table.concat(attrs, ", ") .. "}")
    end
    if #tags > 0 then
        table.insert(parts, "Tags={" .. table.concat(tags, ", ") .. "}")
    end
    return #parts > 0 and (" [" .. table.concat(parts, " | ") .. "]") or ""
end

local function appendTreeLines(lines, root, depth, maxDepth, limit)
    if #lines >= limit or depth > maxDepth then
        return
    end
    local indent = string.rep("  ", depth)
    for _, ch in ipairs(root:GetChildren()) do
        if #lines >= limit then
            table.insert(lines, indent .. "... (truncated)")
            return
        end
        local extra = ""
        if ch:IsA("Model") or ch:IsA("Folder") or ch:IsA("Sound") or ch:IsA("Humanoid") or ch:IsA("Motor6D") or ch:IsA("ParticleEmitter") or ch:IsA("Weld") then
            extra = formatAttrsAndTags(ch)
        end
        table.insert(lines, string.format("%s- %s (%s)%s", indent, ch.Name, ch.ClassName, extra))
        if depth < maxDepth and (#ch:GetChildren() > 0) then
            if ch:IsA("Folder") or ch:IsA("Model") or ch:IsA("BasePart") then
                appendTreeLines(lines, ch, depth + 1, maxDepth, limit)
            end
        end
    end
end

local function dumpRunsDebug()
    local lines = {}
    table.insert(lines, "PlaceId: " .. tostring(game.PlaceId))

    local preload = ReplicatedStorage:FindFirstChild("Preload")
    local passFolder = preload and preload:FindFirstChild("Passenger")
    local passTmpl = passFolder and passFolder:FindFirstChild("Passenger")
    table.insert(lines, "=== Preload.Passenger.Passenger ===")
    if passTmpl then
        appendTreeLines(lines, passTmpl, 0, 3, 90)
    else
        table.insert(lines, "(Not found)")
    end

    table.insert(lines, "")
    table.insert(lines, "=== Workspace Top-Level ===")
    for _, ch in ipairs(Workspace:GetChildren()) do
        table.insert(lines, string.format("- %s (%s) [%d children]%s", ch.Name, ch.ClassName, #ch:GetChildren(), formatAttrsAndTags(ch)))
    end

    local runs = Workspace:FindFirstChild("Runs")
    table.insert(lines, "")
    table.insert(lines, "=== workspace.Runs Tree (max depth 5) ===")
    if runs then
        appendTreeLines(lines, runs, 0, 5, 320)
    else
        table.insert(lines, "(workspace.Runs not found)")
    end

    table.insert(lines, "")
    table.insert(lines, "=== ReplicatedStorage Remotes & Modules ===")
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if #lines >= 400 then
            break
        end
        if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("ModuleScript") then
            table.insert(lines, "- " .. d:GetFullName() .. " (" .. d.ClassName .. ")")
        end
    end

    local dumpText = table.concat(lines, "\n")
    local msgs = {}
    if type(setclipboard) == "function" then
        local okClip = pcall(setclipboard, dumpText)
        if okClip then
            table.insert(msgs, "Copied debug to clipboard")
        end
    end
    if type(writefile) == "function" then
        local okFile = pcall(writefile, CONFIG.DebugFile, dumpText)
        if okFile then
            table.insert(msgs, "Saved " .. CONFIG.DebugFile)
        end
    end
    if #msgs == 0 then
        print(dumpText)
        return true, "Printed debug to F9 Console"
    end
    return true, table.concat(msgs, " & ")
end

local function exportTelemetryJSON()
    if type(writefile) ~= "function" then
        return false, "Executor does not support writefile()"
    end
    local signalsDump = {}
    for _, sig in pairs(ActiveSignals) do
        table.insert(signalsDump, {
            Confirmed = sig.Confirmed,
            Source = sig.Source,
            CodexId = sig.CodexId,
            Title = sig.Title,
            Category = sig.Category,
            TargetPath = sig.Target and sig.Target:GetFullName() or "Destroyed",
        })
    end
    local payload = {
        PlaceId = game.PlaceId,
        ExportedAtUnix = os.time(),
        Stats = {
            Hits = Session.Hits,
            Misses = Session.Misses,
            TotalCoinsParsed = Session.TotalCoinsParsed,
            DiscoveredCount = countMap(Session.Discovered),
            TotalCodexEntries = #ANOMALY_DB,
        },
        Discovered = Session.Discovered,
        WrongTargets = Session.WrongTargets,
        ActiveSignals = signalsDump,
        HintLogs = Session.HintLogs,
    }
    local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
    if not ok then
        return false, "JSONEncode failed"
    end
    local wrote, err = pcall(writefile, CONFIG.OutputFile, encoded)
    if not wrote then
        return false, tostring(err)
    end
    return true, "Saved to " .. CONFIG.OutputFile
end

-- ============================================================================
-- 11. USER INTERFACE (SAFE PARENTING + ALERT BANNER + DARK SUITE)
-- ============================================================================
local function mountScreenGui(gui)
    local candidates = {}
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == "Instance" then
            table.insert(candidates, hui)
        end
    end
    table.insert(candidates, CoreGui)

    local lp = LocalPlayer or Players.LocalPlayer
    if lp then
        local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:WaitForChild("PlayerGui", 5)
        if pg then
            table.insert(candidates, pg)
        end
    end

    for _, parentCandidate in ipairs(candidates) do
        pcall(function()
            local old = parentCandidate:FindFirstChild("FTA_Hub_Gui")
            if old then
                old:Destroy()
            end
        end)
        local ok = pcall(function()
            gui.Parent = parentCandidate
        end)
        if ok and gui.Parent == parentCandidate then
            return parentCandidate
        end
    end
    return nil
end

local function addCorner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    c.Parent = parent
    return c
end

local function addStroke(parent, color, thickness, transparency)
    local s = Instance.new("UIStroke")
    s.Color = color or Color3.fromRGB(55, 65, 90)
    s.Thickness = thickness or 1
    s.Transparency = transparency or 0
    s.Parent = parent
    return s
end

local function addScrollPadding(parent)
    local pad = Instance.new("UIPadding")
    pad.PaddingTop = UDim.new(0, 6)
    pad.PaddingBottom = UDim.new(0, 6)
    pad.PaddingLeft = UDim.new(0, 6)
    pad.PaddingRight = UDim.new(0, 10)
    pad.Parent = parent
    return pad
end

local function buildUI()
    local gui = Instance.new("ScreenGui")
    gui.Name = "FTA_Hub_Gui"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    local mountedParent = mountScreenGui(gui)
    if not mountedParent then
        warn("[FTA Hub] Could not mount ScreenGui to gethui, CoreGui, or PlayerGui.")
        return
    end

    local alertBanner = Instance.new("TextLabel")
    alertBanner.Name = "AlertBanner"
    alertBanner.Size = UDim2.new(0, 420, 0, 32)
    alertBanner.Position = UDim2.new(0.5, -210, 0, 14)
    alertBanner.BackgroundColor3 = Color3.fromRGB(32, 18, 28)
    alertBanner.BackgroundTransparency = 0.08
    alertBanner.Font = Enum.Font.GothamBold
    alertBanner.TextSize = 13
    alertBanner.TextColor3 = Color3.fromRGB(255, 130, 115)
    alertBanner.Visible = false
    alertBanner.Parent = gui
    addCorner(alertBanner, 8)
    addStroke(alertBanner, Color3.fromRGB(255, 108, 92), 1.4, 0.15)

    local alertToken = 0
    function UI.ShowAlert(msg)
        if State.Unloaded then
            return
        end
        alertToken += 1
        local tok = alertToken
        alertBanner.Text = "  " .. tostring(msg) .. "  "
        alertBanner.Visible = true
        task.delay(5, function()
            if not State.Unloaded and alertToken == tok then
                alertBanner.Visible = false
            end
        end)
    end

    local main = Instance.new("Frame")
    main.Name = "MainFrame"
    main.Size = UDim2.new(0, 480, 0, 380)
    main.Position = UDim2.new(0.5, -240, 0.5, -190)
    main.BackgroundColor3 = Color3.fromRGB(16, 19, 27)
    main.BorderSizePixel = 0
    main.ClipsDescendants = true
    main.Parent = gui
    addCorner(main, 10)
    addStroke(main, Color3.fromRGB(64, 130, 220), 1.2, 0.25)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, 38)
    header.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    header.BorderSizePixel = 0
    header.Parent = main

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(1, -96, 1, 0)
    titleLabel.Position = UDim2.new(0, 12, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextSize = 13
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.TextColor3 = Color3.fromRGB(235, 242, 255)
    titleLabel.Text = "FTA Suite  •  Confirmed Anomaly Radar"
    titleLabel.Parent = header

    local function makeHeaderBtn(text, xOffset, bgColor)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 26, 0, 24)
        b.Position = UDim2.new(1, xOffset, 0.5, -12)
        b.BackgroundColor3 = bgColor
        b.Font = Enum.Font.GothamBold
        b.TextSize = 12
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = header
        addCorner(b, 6)
        return b
    end

    local minBtn = makeHeaderBtn("-", -64, Color3.fromRGB(48, 56, 76))
    local hideBtn = makeHeaderBtn("X", -34, Color3.fromRGB(165, 62, 68))

    local dragging, dragStart, startPos = false, nil, nil
    trackConnection(header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
        end
    end))
    trackConnection(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
    trackConnection(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))

    local body = Instance.new("Frame")
    body.Size = UDim2.new(1, 0, 1, -38)
    body.Position = UDim2.new(0, 0, 0, 38)
    body.BackgroundTransparency = 1
    body.Parent = main

    local tabBar = Instance.new("Frame")
    tabBar.Size = UDim2.new(1, -20, 0, 30)
    tabBar.Position = UDim2.new(0, 10, 0, 8)
    tabBar.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    tabBar.BorderSizePixel = 0
    tabBar.Parent = body
    addCorner(tabBar, 7)

    local tabLayout = Instance.new("UIListLayout")
    tabLayout.FillDirection = Enum.FillDirection.Horizontal
    tabLayout.Padding = UDim.new(0, 4)
    tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    tabLayout.Parent = tabBar

    local tabButtons = {}
    local tabPages = {}

    local contentArea = Instance.new("Frame")
    contentArea.Size = UDim2.new(1, -20, 1, -48)
    contentArea.Position = UDim2.new(0, 10, 0, 44)
    contentArea.BackgroundTransparency = 1
    contentArea.Parent = body

    local function switchTab(tabName)
        State.ActiveTab = tabName
        for name, btn in pairs(tabButtons) do
            local active = (name == tabName)
            btn.BackgroundColor3 = active and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(30, 35, 50)
            btn.TextColor3 = active and Color3.new(1, 1, 1) or Color3.fromRGB(175, 188, 214)
        end
        for name, page in pairs(tabPages) do
            page.Visible = (name == tabName)
        end
    end

    local function createTab(name, label)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0.325, 0, 0, 24)
        btn.BackgroundColor3 = Color3.fromRGB(30, 35, 50)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 11
        btn.TextColor3 = Color3.fromRGB(175, 188, 214)
        btn.Text = label
        btn.Parent = tabBar
        addCorner(btn, 5)
        tabButtons[name] = btn

        local page = Instance.new("Frame")
        page.Size = UDim2.fromScale(1, 1)
        page.BackgroundTransparency = 1
        page.Visible = false
        page.Parent = contentArea
        tabPages[name] = page

        btn.MouseButton1Click:Connect(function()
            switchTab(name)
        end)
        return page
    end

    local monitorPage = createTab("Monitor", "Live Monitor (0)")
    local codexPage = createTab("Codex", "Codex (83)")
    local telemetryPage = createTab("Telemetry", "Telemetry & Tools")

    -- ========================================================================
    -- TAB 1: LIVE MONITOR
    -- ========================================================================
    local monTop = Instance.new("Frame")
    monTop.Size = UDim2.new(1, 0, 0, 56)
    monTop.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    monTop.Parent = monitorPage
    addCorner(monTop, 7)

    local monStatus = Instance.new("TextLabel")
    monStatus.Size = UDim2.new(1, -16, 0, 20)
    monStatus.Position = UDim2.new(0, 8, 0, 4)
    monStatus.BackgroundTransparency = 1
    monStatus.Font = Enum.Font.Gotham
    monStatus.TextSize = 11
    monStatus.TextXAlignment = Enum.TextXAlignment.Left
    monStatus.TextTruncate = Enum.TextTruncate.AtEnd
    monStatus.TextColor3 = Color3.fromRGB(175, 195, 225)
    monStatus.Text = "Initializing sensors..."
    monStatus.Parent = monTop

    local function makeActionBtn(parent, text, xPos, width, color)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, width, 0, 24)
        b.Position = UDim2.new(0, xPos, 0, 27)
        b.BackgroundColor3 = color
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = parent
        addCorner(b, 5)
        return b
    end

    local btnRescan = makeActionBtn(monTop, "Rescan", 8, 72, Color3.fromRGB(48, 138, 102))
    local btnAutoGlow = makeActionBtn(monTop, "Auto-Glow: ON", 86, 100, Color3.fromRGB(52, 118, 218))
    local btnClearGlow = makeActionBtn(monTop, "Clear Glow", 192, 78, Color3.fromRGB(160, 68, 72))
    local btnAudioToggle = makeActionBtn(monTop, "NearSound: OFF", 276, 104, Color3.fromRGB(70, 78, 98))
    local btnQuickDump = makeActionBtn(monTop, "Dump", 386, 66, Color3.fromRGB(84, 88, 178))

    local monList = Instance.new("ScrollingFrame")
    monList.Size = UDim2.new(1, 0, 1, -64)
    monList.Position = UDim2.new(0, 0, 0, 62)
    monList.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    monList.BorderSizePixel = 0
    monList.ScrollBarThickness = 5
    monList.CanvasSize = UDim2.new(0, 0, 0, 0)
    monList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    monList.Parent = monitorPage
    addCorner(monList, 7)

    local monLayout = Instance.new("UIListLayout")
    monLayout.Padding = UDim.new(0, 6)
    monLayout.Parent = monList
    addScrollPadding(monList)

    local DistanceLabels = {}

    function UI.RefreshMonitor()
        if State.Unloaded then
            return
        end
        for _, child in ipairs(monList:GetChildren()) do
            if child:IsA("Frame") or child:IsA("TextLabel") then
                child:Destroy()
            end
        end
        table.clear(DistanceLabels)

        local confirmedCount = countConfirmedSignals()
        local glowCount = countMap(ActiveMarkers)
        tabButtons.Monitor.Text = string.format("Live Monitor (%d)", confirmedCount)
        monStatus.Text = string.format(
            "%s:%d | Rigs:%d | Tmpl:%s | Anomalies:%d | Glow:%d",
            State.ScanRootName,
            State.CurrentRunsCount,
            State.PassengersScanned,
            State.TemplateLoaded and "OK" or "?",
            confirmedCount,
            glowCount
        )

        local list = {}
        for _, sig in pairs(ActiveSignals) do
            if sig.Confirmed or CONFIG.ShowAudioSensorsInList then
                table.insert(list, sig)
            end
        end

        if #list == 0 then
            local empty = Instance.new("TextLabel")
            empty.Size = UDim2.new(1, 0, 0, 58)
            empty.BackgroundTransparency = 1
            empty.Font = Enum.Font.Gotham
            empty.TextSize = 11
            empty.TextColor3 = Color3.fromRGB(145, 160, 185)
            empty.Text = string.format(
                "No confirmed anomaly detected yet (Rigs scanned: %d | Preload.Passenger: %s).\nClick 'Dump' if an anomaly was missed to inspect exact rig structure.",
                State.PassengersScanned,
                State.TemplateLoaded and "OK" or "Not found"
            )
            empty.TextWrapped = true
            empty.Parent = monList
            return
        end

        table.sort(list, function(a, b)
            if a.Confirmed ~= b.Confirmed then
                return a.Confirmed == true
            end
            return tostring(a.Title) < tostring(b.Title)
        end)

        for _, sig in ipairs(list) do
            local card = Instance.new("Frame")
            card.Size = UDim2.new(1, 0, 0, 52)
            card.BackgroundColor3 = Color3.fromRGB(28, 33, 47)
            card.Parent = monList
            addCorner(card, 6)

            local bar = Instance.new("Frame")
            bar.Size = UDim2.new(0, 4, 1, -10)
            bar.Position = UDim2.new(0, 5, 0, 5)
            bar.BackgroundColor3 = sig.Color or CATEGORY_COLORS.Default
            bar.BorderSizePixel = 0
            bar.Parent = card
            addCorner(bar, 2)

            local head = Instance.new("TextLabel")
            head.Size = UDim2.new(1, -96, 0, 20)
            head.Position = UDim2.new(0, 16, 0, 5)
            head.BackgroundTransparency = 1
            head.Font = Enum.Font.GothamBold
            head.TextSize = 12
            head.TextXAlignment = Enum.TextXAlignment.Left
            head.TextTruncate = Enum.TextTruncate.AtEnd
            head.TextColor3 = sig.Confirmed and Color3.fromRGB(240, 245, 255) or Color3.fromRGB(165, 175, 195)
            head.Text = string.format("%s  [%s]", sig.Title, sig.Source)
            head.Parent = card

            local sub = Instance.new("TextLabel")
            sub.Size = UDim2.new(1, -96, 0, 20)
            sub.Position = UDim2.new(0, 16, 0, 26)
            sub.BackgroundTransparency = 1
            sub.Font = Enum.Font.Gotham
            sub.TextSize = 11
            sub.TextXAlignment = Enum.TextXAlignment.Left
            sub.TextTruncate = Enum.TextTruncate.AtEnd
            sub.TextColor3 = Color3.fromRGB(168, 182, 208)
            local dist = getDistanceToCamera(sig.Target)
            sub.Text = string.format("%s  •  %s", dist and string.format("%.1fm", dist) or "?m", sig.Detail or "")
            sub.Parent = card

            DistanceLabels[sub] = sig

            if sig.Confirmed then
                local glowBtn = Instance.new("TextButton")
                glowBtn.Size = UDim2.new(0, 68, 0, 26)
                glowBtn.Position = UDim2.new(1, -76, 0.5, -13)
                glowBtn.BackgroundColor3 = Color3.fromRGB(52, 118, 218)
                glowBtn.Font = Enum.Font.GothamBold
                glowBtn.TextSize = 11
                glowBtn.TextColor3 = Color3.new(1, 1, 1)
                glowBtn.Text = "Glow"
                glowBtn.Parent = card
                addCorner(glowBtn, 5)

                glowBtn.MouseButton1Click:Connect(function()
                    if sig.Target and sig.Target.Parent then
                        attachMarker(sig.Target, sig.Label, sig.Color)
                        UI.RefreshMonitor()
                    end
                end)
            else
                local infoBadge = Instance.new("TextLabel")
                infoBadge.Size = UDim2.new(0, 68, 0, 26)
                infoBadge.Position = UDim2.new(1, -76, 0.5, -13)
                infoBadge.BackgroundColor3 = Color3.fromRGB(45, 52, 68)
                infoBadge.Font = Enum.Font.Gotham
                infoBadge.TextSize = 10
                infoBadge.TextColor3 = Color3.fromRGB(170, 180, 200)
                infoBadge.Text = "Audio Only"
                infoBadge.Parent = card
                addCorner(infoBadge, 5)
            end
        end
    end

    btnRescan.MouseButton1Click:Connect(function()
        rescanWorld()
    end)

    btnAutoGlow.MouseButton1Click:Connect(function()
        CONFIG.AutoHighlight = not CONFIG.AutoHighlight
        btnAutoGlow.Text = CONFIG.AutoHighlight and "Auto-Glow: ON" or "Auto-Glow: OFF"
        btnAutoGlow.BackgroundColor3 = CONFIG.AutoHighlight and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(70, 78, 98)
        syncAllAutoHighlights()
        UI.RefreshMonitor()
    end)

    btnClearGlow.MouseButton1Click:Connect(function()
        clearAllMarkers()
        UI.RefreshMonitor()
    end)

    btnAudioToggle.MouseButton1Click:Connect(function()
        CONFIG.ShowAudioSensorsInList = not CONFIG.ShowAudioSensorsInList
        btnAudioToggle.Text = CONFIG.ShowAudioSensorsInList and "NearSound: LIST" or "NearSound: OFF"
        btnAudioToggle.BackgroundColor3 = CONFIG.ShowAudioSensorsInList and Color3.fromRGB(92, 108, 140) or Color3.fromRGB(70, 78, 98)
        UI.RefreshMonitor()
    end)

    btnQuickDump.MouseButton1Click:Connect(function()
        local _, msg = dumpRunsDebug()
        monStatus.Text = msg
        UI.SetStatus(msg)
    end)

    -- ========================================================================
    -- TAB 2: CODEX (83 ANOMALIES)
    -- ========================================================================
    local searchBox = Instance.new("TextBox")
    searchBox.Size = UDim2.new(1, 0, 0, 28)
    searchBox.BackgroundColor3 = Color3.fromRGB(24, 29, 42)
    searchBox.Font = Enum.Font.Gotham
    searchBox.TextSize = 12
    searchBox.TextColor3 = Color3.fromRGB(235, 242, 255)
    searchBox.PlaceholderColor3 = Color3.fromRGB(125, 138, 165)
    searchBox.PlaceholderText = "Search 83 anomalies by Name, Id, Clue, or Tip..."
    searchBox.ClearTextOnFocus = false
    searchBox.Text = ""
    searchBox.Parent = codexPage
    addCorner(searchBox, 6)
    addStroke(searchBox, Color3.fromRGB(48, 58, 82), 1, 0)

    local filterBar = Instance.new("Frame")
    filterBar.Size = UDim2.new(1, 0, 0, 26)
    filterBar.Position = UDim2.new(0, 0, 0, 34)
    filterBar.BackgroundTransparency = 1
    filterBar.Parent = codexPage

    local filterLayout = Instance.new("UIListLayout")
    filterLayout.FillDirection = Enum.FillDirection.Horizontal
    filterLayout.Padding = UDim.new(0, 4)
    filterLayout.Parent = filterBar

    local filterCategories = {
        { Key = "All", Label = "All", Width = 44 },
        { Key = "Distorted Limb", Label = "Limb", Width = 60 },
        { Key = "Illogical Motion", Label = "Motion", Width = 66 },
        { Key = "Supernatural", Label = "Supernatural", Width = 92 },
        { Key = "Event", Label = "Event", Width = 58 },
    }
    local filterBtns = {}

    local codexList = Instance.new("ScrollingFrame")
    codexList.Size = UDim2.new(1, 0, 1, -68)
    codexList.Position = UDim2.new(0, 0, 0, 66)
    codexList.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    codexList.BorderSizePixel = 0
    codexList.ScrollBarThickness = 5
    codexList.CanvasSize = UDim2.new(0, 0, 0, 0)
    codexList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    codexList.Parent = codexPage
    addCorner(codexList, 7)

    local codexLayout = Instance.new("UIListLayout")
    codexLayout.Padding = UDim.new(0, 5)
    codexLayout.Parent = codexList
    addScrollPadding(codexList)

    local CodexCards = {}
    for _, entry in ipairs(ANOMALY_DB) do
        local card = Instance.new("Frame")
        card.Size = UDim2.new(1, 0, 0, 58)
        card.BackgroundColor3 = Color3.fromRGB(28, 33, 47)
        card.Parent = codexList
        addCorner(card, 6)

        local accent = Instance.new("Frame")
        accent.Size = UDim2.new(0, 4, 1, -10)
        accent.Position = UDim2.new(0, 5, 0, 5)
        accent.BackgroundColor3 = CATEGORY_COLORS[entry.Category] or CATEGORY_COLORS.Default
        accent.BorderSizePixel = 0
        accent.Parent = card
        addCorner(accent, 2)

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -20, 0, 18)
        title.Position = UDim2.new(0, 15, 0, 4)
        title.BackgroundTransparency = 1
        title.Font = Enum.Font.GothamBold
        title.TextSize = 12
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextTruncate = Enum.TextTruncate.AtEnd
        title.TextColor3 = Color3.fromRGB(240, 245, 255)
        title.Parent = card

        local tip = Instance.new("TextLabel")
        tip.Size = UDim2.new(1, -20, 0, 30)
        tip.Position = UDim2.new(0, 15, 0, 23)
        tip.BackgroundTransparency = 1
        tip.Font = Enum.Font.Gotham
        tip.TextSize = 11
        tip.TextWrapped = true
        tip.TextXAlignment = Enum.TextXAlignment.Left
        tip.TextYAlignment = Enum.TextYAlignment.Top
        tip.TextColor3 = Color3.fromRGB(168, 182, 208)
        tip.Text = string.format("Clue: %s  |  Tip: %s", entry.Clue, entry.Tip)
        tip.Parent = card

        local searchBlob = string.lower(table.concat({
            entry.Id,
            entry.Name,
            entry.Category,
            entry.Clue,
            entry.Tip,
        }, " "))

        table.insert(CodexCards, {
            Entry = entry,
            Frame = card,
            TitleLabel = title,
            SearchBlob = searchBlob,
        })
    end

    function UI.RefreshCodex()
        if State.Unloaded then
            return
        end
        local q = string.lower(trim(State.SearchQuery))
        for _, item in ipairs(CodexCards) do
            local catMatch = (State.CategoryFilter == "All") or (item.Entry.Category == State.CategoryFilter)
            local textMatch = (q == "") or (string.find(item.SearchBlob, q, 1, true) ~= nil)
            item.Frame.Visible = catMatch and textMatch

            local discovered = Session.Discovered[item.Entry.Id] or Session.Discovered[string.lower(item.Entry.Name)]
            local tag = ""
            if discovered then
                tag = " [FOUND]"
            elseif item.Entry.Limited then
                tag = " [" .. tostring(item.Entry.Limited.Label or "LIMITED") .. "]"
            end
            item.TitleLabel.Text = string.format("%s (%s)  •  %s%s", item.Entry.Name, item.Entry.Id, item.Entry.Category, tag)
            item.TitleLabel.TextColor3 = discovered and Color3.fromRGB(115, 240, 165) or Color3.fromRGB(240, 245, 255)
        end
    end

    for _, f in ipairs(filterCategories) do
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, f.Width, 1, 0)
        b.BackgroundColor3 = (f.Key == "All") and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(30, 35, 50)
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = f.Label
        b.Parent = filterBar
        addCorner(b, 5)
        filterBtns[f.Key] = b

        b.MouseButton1Click:Connect(function()
            State.CategoryFilter = f.Key
            for k, btn in pairs(filterBtns) do
                btn.BackgroundColor3 = (k == f.Key) and Color3.fromRGB(52, 118, 218) or Color3.fromRGB(30, 35, 50)
            end
            UI.RefreshCodex()
        end)
    end

    searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        State.SearchQuery = searchBox.Text
        UI.RefreshCodex()
    end)

    -- ========================================================================
    -- TAB 3: TELEMETRY & TOOLS
    -- ========================================================================
    local telSummary = Instance.new("TextLabel")
    telSummary.Size = UDim2.new(1, 0, 0, 44)
    telSummary.BackgroundColor3 = Color3.fromRGB(22, 26, 38)
    telSummary.Font = Enum.Font.GothamBold
    telSummary.TextSize = 12
    telSummary.TextColor3 = Color3.fromRGB(220, 232, 255)
    telSummary.TextWrapped = true
    telSummary.Parent = telemetryPage
    addCorner(telSummary, 7)

    local telBtnRow = Instance.new("Frame")
    telBtnRow.Size = UDim2.new(1, 0, 0, 30)
    telBtnRow.Position = UDim2.new(0, 0, 0, 50)
    telBtnRow.BackgroundTransparency = 1
    telBtnRow.Parent = telemetryPage

    local telBtnLayout = Instance.new("UIListLayout")
    telBtnLayout.FillDirection = Enum.FillDirection.Horizontal
    telBtnLayout.Padding = UDim.new(0, 5)
    telBtnLayout.Parent = telBtnRow

    local function makeTelBtn(text, width, color)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, width, 1, 0)
        b.BackgroundColor3 = color
        b.Font = Enum.Font.GothamBold
        b.TextSize = 11
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = text
        b.Parent = telBtnRow
        addCorner(b, 6)
        return b
    end

    local btnExport = makeTelBtn("Export JSON", 92, Color3.fromRGB(84, 88, 178))
    local btnDumpRuns = makeTelBtn("Dump Runs", 84, Color3.fromRGB(48, 138, 102))
    local btnTestHit = makeTelBtn("Test Hit", 72, Color3.fromRGB(52, 118, 218))
    local btnTestMiss = makeTelBtn("Test Miss", 76, Color3.fromRGB(165, 115, 42))
    local btnUnload = makeTelBtn("Unload", 68, Color3.fromRGB(165, 62, 68))

    local telStatus = Instance.new("TextLabel")
    telStatus.Size = UDim2.new(1, 0, 0, 20)
    telStatus.Position = UDim2.new(0, 0, 0, 84)
    telStatus.BackgroundTransparency = 1
    telStatus.Font = Enum.Font.Gotham
    telStatus.TextSize = 11
    telStatus.TextXAlignment = Enum.TextXAlignment.Left
    telStatus.TextColor3 = Color3.fromRGB(160, 180, 210)
    telStatus.Text = "Toggle Key: RightShift | Mounted to: " .. mountedParent.Name
    telStatus.Parent = telemetryPage

    local logList = Instance.new("ScrollingFrame")
    logList.Size = UDim2.new(1, 0, 1, -110)
    logList.Position = UDim2.new(0, 0, 0, 108)
    logList.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
    logList.BorderSizePixel = 0
    logList.ScrollBarThickness = 5
    logList.CanvasSize = UDim2.new(0, 0, 0, 0)
    logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    logList.Parent = telemetryPage
    addCorner(logList, 7)

    local logLayout = Instance.new("UIListLayout")
    logLayout.Padding = UDim.new(0, 4)
    logLayout.Parent = logList
    addScrollPadding(logList)

    function UI.SetStatus(msg)
        telStatus.Text = tostring(msg)
    end

    function UI.RefreshTelemetry()
        if State.Unloaded then
            return
        end
        local total = Session.Hits + Session.Misses
        local acc = total > 0 and math.floor((Session.Hits / total) * 1000) / 10 or 0
        telSummary.Text = string.format(
            "Hits: %d  |  Misses: %d  |  Accuracy: %.1f%%\nCoins Parsed: %d  |  Discovered: %d / %d",
            Session.Hits,
            Session.Misses,
            acc,
            Session.TotalCoinsParsed,
            countMap(Session.Discovered),
            #ANOMALY_DB
        )

        for _, child in ipairs(logList:GetChildren()) do
            if child:IsA("TextLabel") then
                child:Destroy()
            end
        end

        if #Session.HintLogs == 0 then
            local empty = Instance.new("TextLabel")
            empty.Size = UDim2.new(1, 0, 0, 30)
            empty.BackgroundTransparency = 1
            empty.Font = Enum.Font.Gotham
            empty.TextSize = 11
            empty.TextColor3 = Color3.fromRGB(135, 148, 172)
            empty.Text = "No ReplicatedStorage.Remotes.Hint events captured yet."
            empty.Parent = logList
            return
        end

        for _, entry in ipairs(Session.HintLogs) do
            local row = Instance.new("TextLabel")
            row.Size = UDim2.new(1, 0, 0, 22)
            row.BackgroundColor3 = Color3.fromRGB(28, 33, 47)
            row.Font = Enum.Font.Gotham
            row.TextSize = 11
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.TextTruncate = Enum.TextTruncate.AtEnd
            row.TextColor3 = Color3.fromRGB(215, 226, 248)
            row.Text = string.format(" [%.1fs] [%s] %s", entry.Time, entry.Category, string.gsub(entry.RawMessage, "\n", " | "))
            row.Parent = logList
            addCorner(row, 4)
        end
    end

    btnExport.MouseButton1Click:Connect(function()
        local _, msg = exportTelemetryJSON()
        UI.SetStatus(msg)
    end)

    btnDumpRuns.MouseButton1Click:Connect(function()
        local _, msg = dumpRunsDebug()
        UI.SetStatus(msg)
    end)

    btnTestHit.MouseButton1Click:Connect(function()
        local _, msg = replayLocalHint("Hit")
        UI.SetStatus(msg)
    end)

    btnTestMiss.MouseButton1Click:Connect(function()
        local _, msg = replayLocalHint("Miss")
        UI.SetStatus(msg)
    end)

    local function setMinimized(minimized)
        State.Minimized = minimized
        body.Visible = not minimized
        main.Size = minimized and UDim2.new(0, 480, 0, 38) or UDim2.new(0, 480, 0, 380)
        minBtn.Text = minimized and "+" or "-"
    end

    minBtn.MouseButton1Click:Connect(function()
        setMinimized(not State.Minimized)
    end)

    hideBtn.MouseButton1Click:Connect(function()
        State.UIVisible = false
        gui.Enabled = false
    end)

    trackConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not gameProcessed and input.KeyCode == CONFIG.ToggleKey then
            State.UIVisible = not State.UIVisible
            gui.Enabled = State.UIVisible
        end
    end))

    task.spawn(function()
        while not State.Unloaded do
            task.wait(CONFIG.ScanIntervalSeconds)
            if State.Unloaded then
                break
            end
            pcall(scanRunsForAnomalies)
            if gui.Enabled and not State.Minimized and State.ActiveTab == "Monitor" then
                for label, sig in pairs(DistanceLabels) do
                    if label.Parent and sig.Target and sig.Target.Parent then
                        local dist = getDistanceToCamera(sig.Target)
                        label.Text = string.format("%s  •  %s", dist and string.format("%.1fm", dist) or "?m", sig.Detail or "")
                    end
                end
            end
        end
    end)

    local function unloadAll()
        if State.Unloaded then
            return
        end
        State.Unloaded = true
        for _, conn in ipairs(Connections) do
            pcall(function()
                conn:Disconnect()
            end)
        end
        table.clear(Connections)
        clearAllMarkers()
        table.clear(ActiveSignals)
        table.clear(NotifiedSignalKeys)
        if gui and gui.Parent then
            pcall(gui.Destroy, gui)
        end
        env.FTA_Hub = nil
        env.FTA_Hub_Cleanup = nil
    end

    btnUnload.MouseButton1Click:Connect(unloadAll)

    env.FTA_Hub_Cleanup = unloadAll
    env.FTA_Hub = {
        Unload = unloadAll,
        Rescan = rescanWorld,
        DumpRunsDebug = dumpRunsDebug,
        ClearHighlights = clearAllMarkers,
        ExportJSON = exportTelemetryJSON,
        LookupAnomaly = lookupCodex,
        ReplayLocalHint = replayLocalHint,
        ToggleUI = function()
            State.UIVisible = not State.UIVisible
            gui.Enabled = State.UIVisible
            return State.UIVisible
        end,
        GetStats = function()
            return {
                Hits = Session.Hits,
                Misses = Session.Misses,
                TotalCoinsParsed = Session.TotalCoinsParsed,
                Discovered = Session.Discovered,
                PassengersScanned = State.PassengersScanned,
                TemplateLoaded = State.TemplateLoaded,
                ConfirmedSignals = countConfirmedSignals(),
                ActiveMarkers = countMap(ActiveMarkers),
                CodexCount = #ANOMALY_DB,
            }
        end,
    }

    switchTab("Monitor")
    UI.RefreshCodex()
    UI.RefreshTelemetry()
    UI.RefreshMonitor()
end

-- ============================================================================
-- 12. BOOTSTRAP
-- ============================================================================
local okUI, errUI = pcall(buildUI)
if not okUI then
    warn("[FTA Hub] UI initialization error:", errUI)
end
pcall(initSensors)
pcall(rescanWorld)
