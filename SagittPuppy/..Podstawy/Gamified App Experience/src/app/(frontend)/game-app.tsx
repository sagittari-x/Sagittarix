'use client'

import {
  Award,
  BarChart3,
  Bell,
  BookOpen,
  Check,
  ChevronRight,
  CircleHelp,
  Clock3,
  Flame,
  Gamepad2,
  Home,
  LockKeyhole,
  Menu,
  MessageSquareQuote,
  Pause,
  Play,
  Plus,
  RotateCcw,
  Settings,
  ShieldCheck,
  Sparkles,
  Star,
  Swords,
  Target,
  Timer,
  Trophy,
  X,
  Zap,
  type LucideIcon,
} from 'lucide-react'
import { useEffect, useMemo, useState } from 'react'

type Section =
  | 'Home'
  | 'Tasks'
  | 'Progress'
  | 'Achievements'
  | 'Academy'
  | 'Phrases'
  | 'Locked Up'
  | 'Settings'

type Quest = {
  id: number
  title: string
  description: string
  xp: number
  category: string
  difficulty: 'Easy' | 'Medium' | 'Hard'
  completed: boolean
}

type PlayerState = {
  xp: number
  level: number
  streak: number
  credits: number
  focus: number
  completed: number
  skipped: number
  trainingProgress: number
  lockedSeconds: number
  timerRunning: boolean
  phraseEnabled: boolean
  soundEnabled: boolean
  neutralMode: boolean
}

const initialPlayer: PlayerState = {
  xp: 1280,
  level: 7,
  streak: 12,
  credits: 340,
  focus: 68,
  completed: 24,
  skipped: 2,
  trainingProgress: 64,
  lockedSeconds: 0,
  timerRunning: false,
  phraseEnabled: true,
  soundEnabled: true,
  neutralMode: false,
}

const initialQuests: Quest[] = [
  {
    id: 1,
    title: 'Morning Momentum',
    description: 'Complete a focused 20-minute practice block.',
    xp: 120,
    category: 'Daily',
    difficulty: 'Easy',
    completed: false,
  },
  {
    id: 2,
    title: 'Keep the Beat',
    description: 'Hold the rhythm through three complete rounds.',
    xp: 180,
    category: 'Trainer',
    difficulty: 'Medium',
    completed: false,
  },
  {
    id: 3,
    title: 'Academy Review',
    description: 'Finish the next module in your active course.',
    xp: 250,
    category: 'Academy',
    difficulty: 'Hard',
    completed: false,
  },
  {
    id: 4,
    title: 'Plan Tomorrow',
    description: 'Choose tomorrow’s goal and prepare your session.',
    xp: 80,
    category: 'Planning',
    difficulty: 'Easy',
    completed: true,
  },
]

const navItems: { label: Section; icon: LucideIcon }[] = [
  { label: 'Home', icon: Home },
  { label: 'Tasks', icon: Swords },
  { label: 'Progress', icon: BarChart3 },
  { label: 'Achievements', icon: Trophy },
  { label: 'Academy', icon: BookOpen },
  { label: 'Phrases', icon: MessageSquareQuote },
  { label: 'Locked Up', icon: LockKeyhole },
  { label: 'Settings', icon: Settings },
]

const phrases = [
  'Small wins stack into legendary days.',
  'Your next level starts with one focused move.',
  'Consistency is your strongest power-up.',
]

const sectionCopy: Record<
  Exclude<Section, 'Home'>,
  { kicker: string; title: string; body: string }
> = {
  Tasks: {
    kicker: 'Quest log',
    title: 'Choose your next mission',
    body: 'Complete quests to earn XP. Skipped quests stay in your history but award no XP.',
  },
  Progress: {
    kicker: 'Player stats',
    title: 'Your adventure so far',
    body: 'Track momentum, activity, Academy progress, and personal bests.',
  },
  Achievements: {
    kicker: 'Trophy room',
    title: 'Milestones worth celebrating',
    body: 'Achievements are yours to unlock and manage. Keep building your collection.',
  },
  Academy: {
    kicker: 'Training grounds',
    title: 'Advance through the Academy',
    body: 'Continue structured courses or jump into a standalone trainer mode.',
  },
  Phrases: {
    kicker: 'Motivation deck',
    title: 'Words for the journey',
    body: 'Manage the phrases eligible for banners and scheduled notifications.',
  },
  'Locked Up': {
    kicker: 'Manual session',
    title: 'Session tracker',
    body: 'Start and finish on your terms. The app records only the time you confirm.',
  },
  Settings: {
    kicker: 'Game options',
    title: 'Tune your experience',
    body: 'Configure feedback, privacy, reminders, and local app behavior.',
  },
}

function loadStored<T>(key: string, fallback: T): T {
  if (typeof window === 'undefined') return fallback
  try {
    const value = window.localStorage.getItem(key)
    return value ? (JSON.parse(value) as T) : fallback
  } catch {
    return fallback
  }
}

function formatTime(seconds: number) {
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor((seconds % 3600) / 60)
  const secs = seconds % 60
  return [hours, minutes, secs].map((value) => String(value).padStart(2, '0')).join(':')
}

export default function GameApp() {
  const [section, setSection] = useState<Section>('Home')
  const [player, setPlayer] = useState<PlayerState>(initialPlayer)
  const [quests, setQuests] = useState<Quest[]>(initialQuests)
  const [activePhrase, setActivePhrase] = useState(0)
  const [menuOpen, setMenuOpen] = useState(false)
  const [notice, setNotice] = useState('')
  const [ready, setReady] = useState(false)

  useEffect(() => {
    setPlayer(loadStored('goodboy-player', initialPlayer))
    setQuests(loadStored('goodboy-quests', initialQuests))
    setReady(true)
  }, [])

  useEffect(() => {
    if (!ready) return
    window.localStorage.setItem('goodboy-player', JSON.stringify(player))
  }, [player, ready])

  useEffect(() => {
    if (!ready) return
    window.localStorage.setItem('goodboy-quests', JSON.stringify(quests))
  }, [quests, ready])

  useEffect(() => {
    if (!player.timerRunning) return
    const timer = window.setInterval(() => {
      setPlayer((current) => ({ ...current, lockedSeconds: current.lockedSeconds + 1 }))
    }, 1000)
    return () => window.clearInterval(timer)
  }, [player.timerRunning])

  useEffect(() => {
    if (!notice) return
    const timer = window.setTimeout(() => setNotice(''), 2600)
    return () => window.clearTimeout(timer)
  }, [notice])

  const xpInLevel = player.xp % 500
  const xpPercent = Math.min(100, (xpInLevel / 500) * 100)
  const dailyDone = quests.filter((quest) => quest.completed).length
  const activeQuest = quests.find((quest) => !quest.completed) ?? quests[0]

  const activity = useMemo(() => {
    return [28, 52, 36, 68, 48, 82, Math.min(94, 52 + dailyDone * 10)]
  }, [dailyDone])

  function completeQuest(id: number) {
    const quest = quests.find((item) => item.id === id)
    if (!quest || quest.completed) return
    setQuests((current) =>
      current.map((item) => (item.id === id ? { ...item, completed: true } : item)),
    )
    setPlayer((current) => {
      const nextXp = current.xp + quest.xp
      return {
        ...current,
        xp: nextXp,
        level: Math.floor(nextXp / 500) + 5,
        credits: current.credits + Math.round(quest.xp / 10),
        completed: current.completed + 1,
      }
    })
    setNotice(`Quest complete · +${quest.xp} XP`)
  }

  function skipQuest(id: number) {
    const quest = quests.find((item) => item.id === id)
    if (!quest) return
    setQuests((current) => current.filter((item) => item.id !== id))
    setPlayer((current) => ({ ...current, skipped: current.skipped + 1 }))
    setNotice('Quest skipped · no XP awarded')
  }

  function addQuest() {
    const nextId = Math.max(...quests.map((quest) => quest.id), 0) + 1
    setQuests((current) => [
      ...current,
      {
        id: nextId,
        title: `Custom Quest ${nextId}`,
        description: 'A new personal challenge, ready for your details.',
        xp: 100,
        category: 'Custom',
        difficulty: 'Easy',
        completed: false,
      },
    ])
    setNotice('New custom quest added')
  }

  function changeSection(next: Section) {
    setSection(next)
    setMenuOpen(false)
  }

  return (
    <main className="soft-game min-h-screen bg-[#17182d] text-[#eeeaff]">
      <div className="game-shell min-h-screen lg:grid lg:grid-cols-[240px_1fr]">
        <aside
          className={`fixed inset-y-0 left-0 z-50 flex w-[260px] flex-col border-r-2 border-[#4b4d75] bg-[#20223c] p-4 text-white transition-transform lg:sticky lg:top-0 lg:h-screen lg:w-auto lg:translate-x-0 ${
            menuOpen ? 'translate-x-0' : '-translate-x-full'
          }`}
        >
          <div className="mb-7 flex items-center justify-between px-2 pt-1">
            <button
              className="flex items-center gap-3 text-left"
              onClick={() => changeSection('Home')}
            >
              <span className="grid size-11 rotate-[-4deg] place-items-center rounded-xl border-2 border-[#4b4d75] bg-[#78cbed] text-[#20213a] shadow-[3px_3px_0_#091d18]">
                <Gamepad2 size={24} strokeWidth={2.8} />
              </span>
              <span>
                <span className="block font-black uppercase leading-none tracking-[-0.04em]">
                  Good Boy
                </span>
                <span className="mt-1 block text-[10px] font-bold uppercase tracking-[0.2em] text-[#aeb2d0]">
                  Quest mode
                </span>
              </span>
            </button>
            <button
              className="rounded-lg p-2 text-[#aeb2d0] hover:bg-white/5 lg:hidden"
              onClick={() => setMenuOpen(false)}
              aria-label="Close navigation"
            >
              <X size={20} />
            </button>
          </div>

          <nav className="space-y-1.5" aria-label="Primary navigation">
            {navItems.map(({ label, icon: Icon }) => (
              <button
                key={label}
                onClick={() => changeSection(label)}
                className={`group flex w-full items-center gap-3 rounded-xl border-2 px-3 py-2.5 text-left text-sm font-extrabold transition ${
                  section === label
                    ? 'border-[#4b4d75] bg-[#78cbed] text-[#20213a] shadow-[3px_3px_0_#091d18]'
                    : 'border-transparent text-[#d9d9ef] hover:border-white/10 hover:bg-white/5 hover:text-white'
                }`}
              >
                <Icon size={18} strokeWidth={2.6} />
                <span>{label}</span>
                {label === 'Academy' && (
                  <span className="ml-auto rounded-md bg-[#ee9fbd] px-1.5 py-0.5 text-[9px] font-black text-[#20213a]">
                    NEW
                  </span>
                )}
              </button>
            ))}
          </nav>

          <div className="mt-auto rounded-2xl border-2 border-[#081b16] bg-[#17182d] p-3 shadow-[3px_3px_0_#081b16]">
            <div className="mb-2 flex items-center justify-between text-xs font-black uppercase tracking-wider">
              <span>Daily streak</span>
              <Flame size={17} className="text-[#ff8e66]" fill="currentColor" />
            </div>
            <div className="flex items-end gap-2">
              <span className="text-3xl font-black text-[#78cbed]">{player.streak}</span>
              <span className="pb-1 text-xs font-bold text-[#aeb2d0]">days strong</span>
            </div>
            <div className="mt-3 grid grid-cols-7 gap-1">
              {['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((day, index) => (
                <div key={`${day}-${index}`} className="text-center">
                  <div
                    className={`mx-auto mb-1 grid size-5 place-items-center rounded-md border ${
                      index < 5
                        ? 'border-[#78cbed] bg-[#78cbed] text-[#20213a]'
                        : 'border-white/20 text-transparent'
                    }`}
                  >
                    {index < 5 && <Check size={12} strokeWidth={4} />}
                  </div>
                  <span className="text-[8px] font-bold text-[#8990b8]">{day}</span>
                </div>
              ))}
            </div>
          </div>
        </aside>

        {menuOpen && (
          <button
            className="fixed inset-0 z-40 bg-[#061812]/60 backdrop-blur-sm lg:hidden"
            onClick={() => setMenuOpen(false)}
            aria-label="Close menu"
          />
        )}

        <div className="min-w-0">
          <header className="sticky top-0 z-30 flex h-[74px] items-center justify-between border-b-2 border-[#4b4d75] bg-[#20223c]/95 px-4 backdrop-blur md:px-7">
            <div className="flex items-center gap-3">
              <button
                className="game-button grid size-10 place-items-center bg-[#292b4b] lg:hidden"
                onClick={() => setMenuOpen(true)}
                aria-label="Open navigation"
              >
                <Menu size={20} />
              </button>
              <div>
                <p className="text-[10px] font-black uppercase tracking-[0.2em] text-[#a9afd0]">
                  Player dashboard
                </p>
                <h1 className="text-lg font-black tracking-[-0.03em]">{section}</h1>
              </div>
            </div>

            <div className="flex items-center gap-2 sm:gap-3">
              <div className="hidden items-center gap-2 rounded-xl border-2 border-[#4b4d75] bg-[#292b4b] px-3 py-2 text-xs font-black shadow-[0_3px_10px_#080a1b66] sm:flex">
                <Zap size={16} className="text-[#e3a200]" fill="currentColor" />
                {player.credits}
              </div>
              <button
                className="game-button relative grid size-10 place-items-center bg-[#292b4b]"
                aria-label="Notifications"
              >
                <Bell size={18} />
                <span className="absolute -right-1 -top-1 size-3 rounded-full border-2 border-[#4b4d75] bg-[#ff765f]" />
              </button>
              <div className="flex items-center gap-2 rounded-xl border-2 border-[#4b4d75] bg-[#292b4b] py-1.5 pl-1.5 pr-2.5 shadow-[0_3px_10px_#080a1b66]">
                <div className="grid size-8 place-items-center rounded-lg bg-[#78cbed]">
                  <ShieldCheck size={20} />
                </div>
                <div className="hidden sm:block">
                  <p className="text-[9px] font-black uppercase tracking-widest text-[#a9afd0]">
                    Level
                  </p>
                  <p className="text-xs font-black">{player.level}</p>
                </div>
              </div>
            </div>
          </header>

          <div className="mx-auto max-w-[1440px] p-4 pb-24 md:p-7 lg:p-8">
            {section === 'Home' ? (
              <HomeDashboard
                activeQuest={activeQuest}
                activity={activity}
                dailyDone={dailyDone}
                player={player}
                xpInLevel={xpInLevel}
                xpPercent={xpPercent}
                phrase={phrases[activePhrase]}
                onComplete={() => completeQuest(activeQuest.id)}
                onSkip={() => skipQuest(activeQuest.id)}
                onNextPhrase={() => setActivePhrase((current) => (current + 1) % phrases.length)}
                onNavigate={changeSection}
              />
            ) : (
              <SectionView
                section={section}
                player={player}
                quests={quests}
                activity={activity}
                phrase={phrases[activePhrase]}
                onComplete={completeQuest}
                onAddQuest={addQuest}
                onNextPhrase={() => setActivePhrase((current) => (current + 1) % phrases.length)}
                setPlayer={setPlayer}
                setNotice={setNotice}
              />
            )}
          </div>
        </div>
      </div>

      <div className="game-taskbar fixed inset-x-0 bottom-0 z-[60] flex h-12 items-center gap-3 border-t border-[#5d628d] bg-[#292b4b]/95 px-3 text-xs font-bold text-[#eeeaff] shadow-[0_-6px_24px_#080a1b66] backdrop-blur lg:left-[240px]">
        <div className="flex items-center gap-2 font-black">
          <Gamepad2 size={17} className="text-[#ee9fbd]" />
          <span className="hidden sm:inline">Good Boy</span>
        </div>
        <span className="rounded-lg border border-[#5d628d] bg-[#20223c] px-2 py-1 text-[10px]">
          LV {player.level}
        </span>
        <div className="hidden w-28 overflow-hidden rounded-full bg-[#11162d] sm:block">
          <div
            className="h-2 rounded-full bg-gradient-to-r from-[#78cbed] to-[#ee9fbd]"
            style={{ width: `${xpPercent}%` }}
          />
        </div>
        <span className="min-w-0 flex-1 truncate text-right text-[10px] text-[#b8b8d9] sm:text-left">
          {player.timerRunning
            ? `Session · ${formatTime(player.lockedSeconds)}`
            : `${section} · ready`}
        </span>
        <span className="rounded-lg border border-[#5d628d] bg-[#20223c] px-2 py-1 text-[#f3c47b]">
          <Zap size={12} className="mr-1 inline" fill="currentColor" />
          {player.credits}
        </span>
        <button
          disabled={!player.timerRunning}
          onClick={() => setPlayer((current) => ({ ...current, timerRunning: false }))}
          className="rounded-lg border border-[#ee9fbd] bg-[#5b3149] px-3 py-1.5 text-[10px] font-black text-white disabled:border-[#45496f] disabled:bg-[#24263f] disabled:text-[#747897]"
        >
          STOP
        </button>
      </div>

      {notice && (
        <div className="fixed bottom-16 left-1/2 z-[70] flex -translate-x-1/2 items-center gap-2 rounded-xl border-2 border-[#4b4d75] bg-[#20223c] px-4 py-3 text-sm font-black text-white shadow-[0_5px_16px_#080a1b88]">
          <Sparkles size={17} className="text-[#78cbed]" />
          {notice}
        </div>
      )}
    </main>
  )
}

function HomeDashboard({
  activeQuest,
  activity,
  dailyDone,
  player,
  xpInLevel,
  xpPercent,
  phrase,
  onComplete,
  onSkip,
  onNextPhrase,
  onNavigate,
}: {
  activeQuest: Quest
  activity: number[]
  dailyDone: number
  player: PlayerState
  xpInLevel: number
  xpPercent: number
  phrase: string
  onComplete: () => void
  onSkip: () => void
  onNextPhrase: () => void
  onNavigate: (section: Section) => void
}) {
  return (
    <div className="space-y-6">
      <section className="flex flex-col justify-between gap-5 md:flex-row md:items-end">
        <div>
          <p className="mb-2 flex items-center gap-2 text-xs font-black uppercase tracking-[0.22em] text-[#a9afd0]">
            <Sparkles size={15} className="text-[#d17500]" />
            Tuesday · Adventure day 24
          </p>
          <h2 className="max-w-2xl text-3xl font-black leading-[0.96] tracking-[-0.055em] sm:text-5xl">
            Ready for your next <span className="text-[#78cbed]">power-up?</span>
          </h2>
        </div>
        <div className="game-card min-w-[250px] bg-[#292b4b] p-4">
          <div className="mb-2 flex items-center justify-between text-xs font-black">
            <span>LEVEL {player.level}</span>
            <span className="text-[#78cbed]">{xpInLevel} / 500 XP</span>
          </div>
          <div className="h-3 overflow-hidden rounded-full border-2 border-[#4b4d75] bg-[#e8e3d6]">
            <div className="h-full bg-[#78cbed]" style={{ width: `${xpPercent}%` }} />
          </div>
          <p className="mt-2 text-[10px] font-bold text-[#a9afd0]">
            {500 - xpInLevel} XP until next level
          </p>
        </div>
      </section>

      <section className="grid gap-5 xl:grid-cols-[1.55fr_0.75fr]">
        <div className="quest-card relative overflow-hidden rounded-[24px] border-2 border-[#4b4d75] bg-[#20223c] p-5 text-white shadow-[0_7px_20px_#080a1b88] sm:p-7">
          <div className="quest-grid absolute inset-0 opacity-40" />
          <div className="relative z-10">
            <div className="mb-7 flex items-center justify-between">
              <span className="rounded-lg border-2 border-[#4b4d75] bg-[#78cbed] px-3 py-1 text-[10px] font-black uppercase tracking-widest text-[#20213a] shadow-[2px_2px_0_#081d17]">
                Active quest
              </span>
              <span className="flex items-center gap-1.5 text-xs font-black text-[#78cbed]">
                <Star size={15} fill="currentColor" /> +{activeQuest.xp} XP
              </span>
            </div>

            <div className="grid gap-6 sm:grid-cols-[1fr_160px] sm:items-center">
              <div>
                <p className="mb-2 text-xs font-black uppercase tracking-[0.16em] text-[#aab7db]">
                  {activeQuest.category} mission · {activeQuest.difficulty}
                </p>
                <h3 className="text-3xl font-black leading-none tracking-[-0.04em] sm:text-4xl">
                  {activeQuest.title}
                </h3>
                <p className="mt-3 max-w-xl text-sm font-medium leading-6 text-[#c4c7e5]">
                  {activeQuest.description}
                </p>
                <div className="mt-6 flex flex-wrap gap-3">
                  <button
                    onClick={onComplete}
                    className="flex items-center gap-2 rounded-xl border-2 border-[#090d1c] bg-[#78cbed] px-5 py-3 text-sm font-black text-[#20213a] shadow-[3px_3px_0_#081d17] transition hover:-translate-y-0.5 hover:shadow-[4px_5px_0_#081d17] active:translate-y-0 active:shadow-none"
                  >
                    <Check size={18} strokeWidth={3} /> Complete quest
                  </button>
                  <button
                    onClick={onSkip}
                    className="rounded-xl border-2 border-white/30 px-4 py-3 text-sm font-black text-white transition hover:bg-white/5"
                  >
                    Skip
                  </button>
                </div>
              </div>
              <div className="relative hidden h-40 sm:block">
                <div className="absolute inset-3 rotate-6 rounded-[28px] border-2 border-[#090d1c] bg-[#ee9fbd]" />
                <div className="absolute inset-3 -rotate-6 rounded-[28px] border-2 border-[#090d1c] bg-[#78cbed]" />
                <div className="absolute inset-5 grid place-items-center rounded-[24px] border-2 border-[#090d1c] bg-[#17182d] text-[#78cbed]">
                  <Target size={66} strokeWidth={1.8} />
                </div>
              </div>
            </div>
          </div>
        </div>

        <div className="game-card flex flex-col bg-[#b9a3df] p-5 sm:p-6">
          <div className="mb-6 flex items-center justify-between">
            <div>
              <p className="text-[10px] font-black uppercase tracking-[0.2em] text-[#34304f]">
                Today’s run
              </p>
              <h3 className="mt-1 text-xl font-black">Daily goals</h3>
            </div>
            <span className="grid size-11 place-items-center rounded-xl border-2 border-[#4b4d75] bg-[#292b4b] shadow-[0_3px_10px_#080a1b66]">
              <Target size={22} />
            </span>
          </div>
          <div className="flex flex-1 items-center justify-center py-2">
            <div className="relative grid size-40 place-items-center rounded-full border-[12px] border-[#8b7eb7] bg-[#292b4b] shadow-[inset_0_0_0_1px_#c9c2e6,0_0_0_1px_#20213a]">
              <div className="text-center">
                <p className="text-4xl font-black">
                  {dailyDone}
                  <span className="text-lg text-[#c9c2e6]">/4</span>
                </p>
                <p className="mt-1 text-[10px] font-black uppercase tracking-wider text-[#c9c2e6]">
                  completed
                </p>
              </div>
            </div>
          </div>
          <p className="mt-5 text-center text-xs font-bold text-[#34304f]">
            {Math.max(0, 4 - dailyDone)} more to secure today’s streak
          </p>
        </div>
      </section>

      <section className="grid gap-5 md:grid-cols-3">
        <StatCard
          icon={Trophy}
          color="bg-[#78cbed]"
          label="Quests cleared"
          value={String(player.completed)}
          detail="+6 this week"
        />
        <StatCard
          icon={Flame}
          color="bg-[#ee9fbd]"
          label="Current streak"
          value={`${player.streak} days`}
          detail="Personal best: 18"
        />
        <StatCard
          icon={Zap}
          color="bg-[#78cbed]"
          label="Total XP"
          value={player.xp.toLocaleString()}
          detail="Top 18% this month"
        />
      </section>

      <section className="grid gap-5 xl:grid-cols-[1fr_1fr]">
        <div className="game-card bg-[#292b4b] p-5 sm:p-6">
          <div className="mb-6 flex items-center justify-between">
            <div>
              <p className="text-[10px] font-black uppercase tracking-[0.2em] text-[#a9afd0]">
                Last seven days
              </p>
              <h3 className="mt-1 text-xl font-black">Activity pulse</h3>
            </div>
            <button
              className="game-button grid size-9 place-items-center bg-[#17182d]"
              onClick={() => onNavigate('Progress')}
            >
              <ChevronRight size={18} />
            </button>
          </div>
          <ActivityChart values={activity} />
        </div>

        <div className="game-card overflow-hidden bg-[#4a4268]">
          <div className="grid min-h-[250px] sm:grid-cols-[1fr_180px]">
            <div className="p-6">
              <span className="inline-flex items-center gap-1 rounded-lg border-2 border-[#4b4d75] bg-[#292b4b] px-2.5 py-1 text-[9px] font-black uppercase tracking-wider">
                <BookOpen size={13} /> Academy
              </span>
              <h3 className="mt-5 text-2xl font-black leading-tight tracking-[-0.04em]">
                Foundation Course
              </h3>
              <p className="mt-2 text-sm font-bold text-[#c9c2e6]">Module 3 · Rhythm & focus</p>
              <div className="mt-5 h-3 overflow-hidden rounded-full border-2 border-[#4b4d75] bg-[#343654]">
                <div
                  className="h-full bg-[#8e6be8]"
                  style={{ width: `${player.trainingProgress}%` }}
                />
              </div>
              <div className="mt-2 flex justify-between text-[10px] font-black uppercase text-[#c9c2e6]">
                <span>{player.trainingProgress}% complete</span>
                <span>3 / 5 modules</span>
              </div>
              <button
                onClick={() => onNavigate('Academy')}
                className="mt-5 flex items-center gap-2 rounded-xl border-2 border-[#090d1c] bg-[#343b61] px-4 py-2.5 text-xs font-black text-white shadow-[3px_3px_0_#8e6be8]"
              >
                <Play size={15} fill="currentColor" /> Continue training
              </button>
            </div>
            <div className="relative hidden overflow-hidden border-l-2 border-[#4b4d75] bg-[#39365c] sm:block">
              <div className="absolute left-1/2 top-1/2 grid size-28 -translate-x-1/2 -translate-y-1/2 rotate-6 place-items-center rounded-[28px] border-2 border-[#4b4d75] bg-[#17182d] shadow-[0_7px_20px_#080a1b88]">
                <BookOpen size={54} />
              </div>
              <Star className="absolute left-4 top-5 text-[#ffdd7a]" fill="currentColor" />
              <Sparkles className="absolute bottom-6 right-4 text-[#ee9fbd]" />
            </div>
          </div>
        </div>
      </section>

      <section className="game-card flex flex-col gap-4 bg-[#292b4b] p-5 sm:flex-row sm:items-center sm:justify-between">
        <div className="flex items-start gap-4">
          <span className="grid size-11 shrink-0 place-items-center rounded-xl border-2 border-[#4b4d75] bg-[#78cbed] shadow-[0_3px_10px_#080a1b66]">
            <MessageSquareQuote size={21} />
          </span>
          <div>
            <p className="text-[10px] font-black uppercase tracking-[0.2em] text-[#a9afd0]">
              Power phrase
            </p>
            <p className="mt-1 text-base font-black">“{phrase}”</p>
          </div>
        </div>
        <button
          onClick={onNextPhrase}
          className="game-button flex items-center justify-center gap-2 bg-[#292b4b] px-4 py-2.5 text-xs font-black"
        >
          <RotateCcw size={15} /> New phrase
        </button>
      </section>
    </div>
  )
}

function SectionView({
  section,
  player,
  quests,
  activity,
  phrase,
  onComplete,
  onAddQuest,
  onNextPhrase,
  setPlayer,
  setNotice,
}: {
  section: Exclude<Section, 'Home'>
  player: PlayerState
  quests: Quest[]
  activity: number[]
  phrase: string
  onComplete: (id: number) => void
  onAddQuest: () => void
  onNextPhrase: () => void
  setPlayer: React.Dispatch<React.SetStateAction<PlayerState>>
  setNotice: (notice: string) => void
}) {
  const copy = sectionCopy[section]

  return (
    <div className="space-y-6">
      <section className="flex flex-col gap-4 border-b-2 border-[#4b4d75] pb-6 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <p className="mb-2 text-[10px] font-black uppercase tracking-[0.25em] text-[#78cbed]">
            {copy.kicker}
          </p>
          <h2 className="text-3xl font-black tracking-[-0.05em] sm:text-5xl">{copy.title}</h2>
          <p className="mt-3 max-w-2xl text-sm font-semibold leading-6 text-[#b8b8d9]">
            {copy.body}
          </p>
        </div>
        {section === 'Tasks' && (
          <button
            onClick={onAddQuest}
            className="game-button flex items-center justify-center gap-2 bg-[#78cbed] px-4 py-3 text-sm font-black"
          >
            <Plus size={18} strokeWidth={3} /> New quest
          </button>
        )}
      </section>

      {section === 'Tasks' && (
        <div className="grid gap-4 lg:grid-cols-2">
          {quests.map((quest) => (
            <div
              key={quest.id}
              className={`game-card p-5 ${quest.completed ? 'bg-[#292b4b]' : 'bg-[#292b4b]'}`}
            >
              <div className="flex items-start justify-between gap-4">
                <span
                  className={`grid size-11 shrink-0 place-items-center rounded-xl border-2 border-[#4b4d75] ${quest.completed ? 'bg-[#78cbed]' : 'bg-[#b9a3df]'}`}
                >
                  {quest.completed ? <Check size={21} strokeWidth={3} /> : <Swords size={21} />}
                </span>
                <span className="rounded-lg bg-[#17182d] px-2.5 py-1 text-[10px] font-black uppercase">
                  {quest.difficulty}
                </span>
              </div>
              <h3 className="mt-5 text-xl font-black">{quest.title}</h3>
              <p className="mt-2 text-sm font-medium leading-6 text-[#b8b8d9]">
                {quest.description}
              </p>
              <div className="mt-5 flex items-center justify-between border-t-2 border-[#45496f] pt-4">
                <span className="flex items-center gap-1 text-xs font-black text-[#78cbed]">
                  <Star size={15} fill="currentColor" /> {quest.xp} XP
                </span>
                <button
                  disabled={quest.completed}
                  onClick={() => onComplete(quest.id)}
                  className="rounded-lg border-2 border-[#090d1c] bg-[#343b61] px-3 py-2 text-xs font-black text-white disabled:bg-transparent disabled:text-[#b8b8d9]"
                >
                  {quest.completed ? 'Completed' : 'Complete'}
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {section === 'Progress' && (
        <>
          <div className="grid gap-4 md:grid-cols-4">
            <StatCard
              icon={Zap}
              color="bg-[#78cbed]"
              label="Total XP"
              value={player.xp.toLocaleString()}
              detail={`Level ${player.level}`}
            />
            <StatCard
              icon={Check}
              color="bg-[#78cbed]"
              label="Completed"
              value={String(player.completed)}
              detail="All-time quests"
            />
            <StatCard
              icon={Flame}
              color="bg-[#ee9fbd]"
              label="Streak"
              value={`${player.streak} days`}
              detail="6 days to personal best"
            />
            <StatCard
              icon={Target}
              color="bg-[#4a4268]"
              label="Effectiveness"
              value={`${Math.round((player.completed / (player.completed + player.skipped)) * 100)}%`}
              detail={`${player.skipped} skipped`}
            />
          </div>
          <div className="game-card bg-[#292b4b] p-6">
            <h3 className="text-xl font-black">Weekly activity</h3>
            <p className="mt-1 text-xs font-bold text-[#a9afd0]">
              XP intensity across the current service week
            </p>
            <div className="mt-8">
              <ActivityChart values={activity} large />
            </div>
          </div>
        </>
      )}

      {section === 'Achievements' && <Achievements player={player} setNotice={setNotice} />}

      {section === 'Academy' && (
        <Academy player={player} setPlayer={setPlayer} setNotice={setNotice} />
      )}

      {section === 'Phrases' && (
        <div className="grid gap-5 lg:grid-cols-[1.2fr_0.8fr]">
          <div className="game-card bg-[#292b4b] p-6 sm:p-8">
            <MessageSquareQuote size={34} className="text-[#78cbed]" />
            <p className="mt-8 text-2xl font-black leading-snug tracking-[-0.03em] sm:text-3xl">
              “{phrase}”
            </p>
            <div className="mt-8 flex flex-wrap gap-3">
              <button
                onClick={onNextPhrase}
                className="game-button flex items-center gap-2 bg-[#78cbed] px-4 py-3 text-sm font-black"
              >
                <RotateCcw size={17} /> Draw another
              </button>
              <button
                onClick={() => setNotice('Phrase added to your deck')}
                className="game-button flex items-center gap-2 bg-[#292b4b] px-4 py-3 text-sm font-black"
              >
                <Plus size={17} /> Add phrase
              </button>
            </div>
          </div>
          <div className="game-card bg-[#292b4b] p-6">
            <h3 className="text-xl font-black">Delivery rules</h3>
            <p className="mt-1 text-xs font-bold text-[#a9afd0]">
              Active 09:00–22:00 · maximum 2 per hour
            </p>
            <div className="mt-6 space-y-3">
              <ToggleRow
                label="Phrase banners"
                detail="Show eligible phrases in-app"
                value={player.phraseEnabled}
                onChange={() =>
                  setPlayer((current) => ({ ...current, phraseEnabled: !current.phraseEnabled }))
                }
              />
              <div className="rounded-xl border-2 border-[#45496f] p-4">
                <div className="flex items-center gap-3">
                  <Clock3 size={18} />
                  <span className="text-sm font-black">30 min minimum interval</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {section === 'Locked Up' && (
        <div className="grid gap-5 lg:grid-cols-[1fr_0.8fr]">
          <div className="game-card bg-[#20223c] p-7 text-white">
            <p className="text-[10px] font-black uppercase tracking-[0.22em] text-[#aab7db]">
              Elapsed session time
            </p>
            <p className="mt-4 font-mono text-5xl font-black tracking-[-0.05em] sm:text-7xl">
              {formatTime(player.lockedSeconds)}
            </p>
            <p className="mt-5 max-w-xl text-sm font-medium leading-6 text-[#c4c7e5]">
              This is a manual record only. You remain in control and can pause or finish at any
              time.
            </p>
            <div className="mt-8 flex gap-3">
              <button
                onClick={() =>
                  setPlayer((current) => ({ ...current, timerRunning: !current.timerRunning }))
                }
                className="flex items-center gap-2 rounded-xl border-2 border-[#090d1c] bg-[#78cbed] px-5 py-3 text-sm font-black text-[#20213a] shadow-[3px_3px_0_#081d17]"
              >
                {player.timerRunning ? (
                  <Pause size={18} fill="currentColor" />
                ) : (
                  <Play size={18} fill="currentColor" />
                )}
                {player.timerRunning
                  ? 'Pause session'
                  : player.lockedSeconds
                    ? 'Resume session'
                    : 'Start session'}
              </button>
              {player.lockedSeconds > 0 && (
                <button
                  onClick={() => {
                    setPlayer((current) => ({
                      ...current,
                      timerRunning: false,
                      lockedSeconds: 0,
                      xp: current.xp + 50,
                    }))
                    setNotice('Session recorded · +50 XP')
                  }}
                  className="rounded-xl border-2 border-white/30 px-4 py-3 text-sm font-black"
                >
                  Finish
                </button>
              )}
            </div>
          </div>
          <div className="game-card bg-[#b9a3df] p-6">
            <Timer size={28} />
            <h3 className="mt-5 text-xl font-black">Session notes</h3>
            <div className="mt-5 space-y-3">
              {['Mode: Personal', 'Outfit: None selected', 'Linked course: None'].map((item) => (
                <button
                  key={item}
                  className="flex w-full items-center justify-between rounded-xl border-2 border-[#4b4d75] bg-[#343654] px-4 py-3 text-left text-xs font-black"
                >
                  {item}
                  <ChevronRight size={16} />
                </button>
              ))}
            </div>
          </div>
        </div>
      )}

      {section === 'Settings' && (
        <div className="grid gap-5 lg:grid-cols-2">
          <SettingsCard title="Feedback & privacy" icon={ShieldCheck}>
            <ToggleRow
              label="Completion sounds"
              detail="Play a random enabled sound"
              value={player.soundEnabled}
              onChange={() =>
                setPlayer((current) => ({ ...current, soundEnabled: !current.soundEnabled }))
              }
            />
            <ToggleRow
              label="Neutral mode"
              detail="Use discreet notification wording"
              value={player.neutralMode}
              onChange={() =>
                setPlayer((current) => ({ ...current, neutralMode: !current.neutralMode }))
              }
            />
          </SettingsCard>
          <SettingsCard title="Training defaults" icon={Target}>
            <SettingLine label="Maximum intensity" value="Medium" />
            <SettingLine label="Daily target" value="4 quests" />
            <SettingLine label="Auto-advance" value="On" />
          </SettingsCard>
          <SettingsCard title="Local data" icon={RotateCcw}>
            <p className="text-sm font-medium leading-6 text-[#b8b8d9]">
              Your game progress is saved locally in this browser. Media paths and personal settings
              stay on this device.
            </p>
            <button
              onClick={() => {
                setPlayer(initialPlayer)
                setNotice('Settings restored to defaults')
              }}
              className="mt-4 rounded-xl border-2 border-[#4b4d75] bg-[#292b4b] px-4 py-2.5 text-xs font-black shadow-[0_3px_10px_#080a1b66]"
            >
              Restore defaults
            </button>
          </SettingsCard>
          <SettingsCard title="Need a hand?" icon={CircleHelp}>
            <SettingLine label="Language" value="English" />
            <SettingLine label="Platform mode" value="Local-first" />
            <SettingLine label="LAN sync" value="Optional" />
          </SettingsCard>
        </div>
      )}
    </div>
  )
}

function Achievements({
  player,
  setNotice,
}: {
  player: PlayerState
  setNotice: (notice: string) => void
}) {
  const achievements = [
    {
      title: 'First Steps',
      text: 'Complete your first quest',
      icon: Star,
      unlocked: true,
      color: 'bg-[#b9a3df]',
    },
    {
      title: 'On Fire',
      text: 'Reach a 7-day streak',
      icon: Flame,
      unlocked: player.streak >= 7,
      color: 'bg-[#ee9fbd]',
    },
    {
      title: 'Quest Master',
      text: 'Complete 25 quests',
      icon: Swords,
      unlocked: player.completed >= 25,
      color: 'bg-[#78cbed]',
    },
    {
      title: 'Graduate',
      text: 'Finish an Academy course',
      icon: Award,
      unlocked: player.trainingProgress >= 100,
      color: 'bg-[#4a4268]',
    },
    {
      title: 'Focused',
      text: 'Run a tracked session',
      icon: Timer,
      unlocked: player.lockedSeconds > 0,
      color: 'bg-[#78cbed]',
    },
    {
      title: 'Legend',
      text: 'Reach level 10',
      icon: Trophy,
      unlocked: player.level >= 10,
      color: 'bg-[#ee9fbd]',
    },
  ]

  return (
    <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
      {achievements.map(({ title, text, icon: Icon, unlocked, color }) => (
        <button
          key={title}
          onClick={() =>
            setNotice(unlocked ? `${title} is already unlocked` : `${title} remains locked`)
          }
          className={`game-card p-5 text-left transition hover:-translate-y-1 ${unlocked ? 'bg-[#292b4b]' : 'bg-[#24263f] opacity-60 grayscale'}`}
        >
          <span
            className={`grid size-14 place-items-center rounded-2xl border-2 border-[#4b4d75] shadow-[0_4px_12px_#080a1b77] ${color}`}
          >
            {unlocked ? <Icon size={26} /> : <LockKeyhole size={24} />}
          </span>
          <h3 className="mt-5 text-lg font-black">{title}</h3>
          <p className="mt-1 text-xs font-bold text-[#a9afd0]">{text}</p>
          <p className="mt-4 text-[9px] font-black uppercase tracking-[0.18em] text-[#78cbed]">
            {unlocked ? 'Unlocked' : 'Locked'}
          </p>
        </button>
      ))}
    </div>
  )
}

function Academy({
  player,
  setPlayer,
  setNotice,
}: {
  player: PlayerState
  setPlayer: React.Dispatch<React.SetStateAction<PlayerState>>
  setNotice: (notice: string) => void
}) {
  const modes = [
    { title: 'Keep the Beat', detail: 'Rhythm · 3 rounds', icon: Zap, color: 'bg-[#b9a3df]' },
    {
      title: 'Hold Challenge',
      detail: 'Focus · personal best 4:20',
      icon: Timer,
      color: 'bg-[#78cbed]',
    },
    {
      title: 'Reach the Count',
      detail: 'Endurance · target 50',
      icon: Target,
      color: 'bg-[#ee9fbd]',
    },
  ]

  return (
    <>
      <div className="game-card overflow-hidden bg-[#4a4268]">
        <div className="grid gap-6 p-6 md:grid-cols-[1fr_240px] md:p-8">
          <div>
            <span className="rounded-lg border-2 border-[#4b4d75] bg-[#292b4b] px-2.5 py-1 text-[9px] font-black uppercase tracking-widest">
              Active course
            </span>
            <h3 className="mt-5 text-3xl font-black tracking-[-0.04em]">Foundation Course</h3>
            <p className="mt-2 text-sm font-bold text-[#c9c2e6]">Module 3 of 5 · Rhythm & focus</p>
            <div className="mt-7 h-4 overflow-hidden rounded-full border-2 border-[#4b4d75] bg-[#343654]">
              <div
                className="h-full bg-[#8e6be8] transition-all"
                style={{ width: `${player.trainingProgress}%` }}
              />
            </div>
            <div className="mt-2 flex justify-between text-[10px] font-black uppercase">
              <span>{player.trainingProgress}% complete</span>
              <span>Next reward: 300 XP</span>
            </div>
            <button
              onClick={() => {
                setPlayer((current) => ({
                  ...current,
                  trainingProgress: Math.min(100, current.trainingProgress + 12),
                  xp: current.xp + 75,
                }))
                setNotice('Training stage complete · +75 XP')
              }}
              className="mt-7 flex items-center gap-2 rounded-xl border-2 border-[#090d1c] bg-[#343b61] px-5 py-3 text-sm font-black text-white shadow-[3px_3px_0_#8e6be8]"
            >
              <Play size={17} fill="currentColor" /> Run next stage
            </button>
          </div>
          <div className="hidden place-items-center md:grid">
            <div className="grid size-44 rotate-3 place-items-center rounded-[40px] border-2 border-[#4b4d75] bg-[#17182d] shadow-[0_8px_24px_#080a1b88]">
              <BookOpen size={74} />
            </div>
          </div>
        </div>
      </div>
      <div>
        <div className="mb-4 flex items-center justify-between">
          <h3 className="text-xl font-black">Quick trainer modes</h3>
          <button className="text-xs font-black text-[#78cbed]">View all</button>
        </div>
        <div className="grid gap-4 md:grid-cols-3">
          {modes.map(({ title, detail, icon: Icon, color }) => (
            <button
              key={title}
              onClick={() => setNotice(`${title} ready to start`)}
              className="game-card group bg-[#292b4b] p-5 text-left transition hover:-translate-y-1"
            >
              <span
                className={`grid size-11 place-items-center rounded-xl border-2 border-[#4b4d75] ${color}`}
              >
                <Icon size={21} />
              </span>
              <h4 className="mt-5 font-black">{title}</h4>
              <p className="mt-1 text-xs font-bold text-[#a9afd0]">{detail}</p>
              <span className="mt-5 flex items-center gap-1 text-xs font-black text-[#78cbed]">
                Start mode{' '}
                <ChevronRight size={14} className="transition group-hover:translate-x-1" />
              </span>
            </button>
          ))}
        </div>
      </div>
    </>
  )
}

function StatCard({
  icon: Icon,
  color,
  label,
  value,
  detail,
}: {
  icon: LucideIcon
  color: string
  label: string
  value: string
  detail: string
}) {
  return (
    <div className="game-card flex items-center gap-4 bg-[#292b4b] p-4">
      <span
        className={`grid size-12 shrink-0 place-items-center rounded-xl border-2 border-[#4b4d75] ${color}`}
      >
        <Icon size={22} />
      </span>
      <div className="min-w-0">
        <p className="text-[9px] font-black uppercase tracking-[0.18em] text-[#a9afd0]">{label}</p>
        <p className="mt-0.5 truncate text-xl font-black tracking-[-0.03em]">{value}</p>
        <p className="mt-0.5 text-[10px] font-bold text-[#78cbed]">{detail}</p>
      </div>
    </div>
  )
}

function ActivityChart({ values, large = false }: { values: number[]; large?: boolean }) {
  return (
    <div className={`flex items-end justify-between gap-2 ${large ? 'h-64' : 'h-32'}`}>
      {values.map((value, index) => (
        <div key={index} className="flex h-full flex-1 flex-col items-center justify-end gap-2">
          <div className="relative flex h-full w-full items-end rounded-lg bg-[#11162d]">
            <div
              className={`w-full rounded-lg border-2 border-[#4b4d75] ${index === values.length - 1 ? 'bg-[#78cbed]' : 'bg-[#78cbed]'}`}
              style={{ height: `${value}%` }}
            />
          </div>
          <span className="text-[9px] font-black text-[#a9afd0]">
            {['M', 'T', 'W', 'T', 'F', 'S', 'S'][index]}
          </span>
        </div>
      ))}
    </div>
  )
}

function ToggleRow({
  label,
  detail,
  value,
  onChange,
}: {
  label: string
  detail: string
  value: boolean
  onChange: () => void
}) {
  return (
    <button
      onClick={onChange}
      className="flex w-full items-center justify-between gap-4 rounded-xl border-2 border-[#45496f] p-4 text-left"
    >
      <span>
        <span className="block text-sm font-black">{label}</span>
        <span className="mt-1 block text-[10px] font-bold text-[#a9afd0]">{detail}</span>
      </span>
      <span
        className={`flex h-7 w-12 shrink-0 items-center rounded-full border-2 border-[#4b4d75] p-0.5 transition ${value ? 'justify-end bg-[#78cbed]' : 'justify-start bg-[#45496f]'}`}
      >
        <span className="size-4 rounded-full border-2 border-[#4b4d75] bg-[#292b4b]" />
      </span>
    </button>
  )
}

function SettingsCard({
  title,
  icon: Icon,
  children,
}: {
  title: string
  icon: LucideIcon
  children: React.ReactNode
}) {
  return (
    <div className="game-card bg-[#292b4b] p-6">
      <div className="mb-5 flex items-center gap-3">
        <span className="grid size-10 place-items-center rounded-xl border-2 border-[#4b4d75] bg-[#292b4b]">
          <Icon size={19} />
        </span>
        <h3 className="text-lg font-black">{title}</h3>
      </div>
      <div className="space-y-3">{children}</div>
    </div>
  )
}

function SettingLine({ label, value }: { label: string; value: string }) {
  return (
    <button className="flex w-full items-center justify-between rounded-xl border-2 border-[#45496f] px-4 py-3 text-left">
      <span className="text-sm font-black">{label}</span>
      <span className="flex items-center gap-1 text-xs font-bold text-[#78cbed]">
        {value}
        <ChevronRight size={15} />
      </span>
    </button>
  )
}
