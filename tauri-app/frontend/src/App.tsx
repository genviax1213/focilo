import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { CheckCircle2, Clock3, Flame, Sparkles, Target, Trash2 } from 'lucide-react'
import { createTask, deleteTask, fetchDashboard, recordFocusSession, updateTask } from './api'
import type { DashboardResponse, Task, TaskList } from './types'

type LoadState = 'idle' | 'loading' | 'ready' | 'error'
type ProgressDrafts = Record<number, number>
type TaskDraft = { title: string; estimate: string }
type TaskDrafts = Record<number, TaskDraft>
type DeleteState = { taskId: number; title: string } | null
type DragState = { task: Task } | null
type DropMarker = { listId: number; index: number } | null

const INITIAL_TASK_DRAFT: TaskDraft = { title: '', estimate: '' }
const MIN_ESTIMATE = 5
const MAX_ESTIMATE = 480

function clamp(value: number, min: number, max: number) {
  return Math.max(min, Math.min(max, value))
}

function isShippedList(list: TaskList) {
  return list.name.toLowerCase().includes('shipped')
}

function reopenedProgressForList(list: TaskList) {
  return list.name.toLowerCase().includes('focus') ? 50 : 0
}

function App() {
  const [state, setState] = useState<LoadState>('idle')
  const [dashboard, setDashboard] = useState<DashboardResponse | null>(null)
  const [error, setError] = useState('')
  const [isComposerOpen, setIsComposerOpen] = useState(false)
  const [taskDrafts, setTaskDrafts] = useState<TaskDrafts>({})
  const [progressDrafts, setProgressDrafts] = useState<ProgressDrafts>({})
  const [focusedTaskId, setFocusedTaskId] = useState<number | null>(null)
  const [timerRunning, setTimerRunning] = useState(false)
  const [pendingDelete, setPendingDelete] = useState<DeleteState>(null)
  const [dragState, setDragState] = useState<DragState>(null)
  const [dropMarker, setDropMarker] = useState<DropMarker>(null)

  const composerRef = useRef<HTMLElement | null>(null)
  const composerFirstInputRef = useRef<HTMLInputElement | null>(null)
  const composerTriggerRef = useRef<HTMLButtonElement | null>(null)

  const progress = useMemo(() => {
    if (!dashboard || dashboard.kpis.tasks_total === 0) return 0
    return Math.round((dashboard.kpis.tasks_done / dashboard.kpis.tasks_total) * 100)
  }, [dashboard])

  const boardLists = useMemo(() => dashboard?.workspace.task_lists ?? [], [dashboard])
  const focusList = useMemo(
    () => boardLists.find((list) => list.name.toLowerCase().includes('focus')) ?? null,
    [boardLists],
  )
  const focusTasks = useMemo(() => focusList?.tasks ?? [], [focusList])
  const composerLists = useMemo(() => boardLists.slice(0, 3), [boardLists])
  const listMap = useMemo(() => new Map(boardLists.map((list) => [list.id, list])), [boardLists])
  const activeFocusedTaskId = useMemo(() => {
    if (!focusTasks.length) return null
    if (focusedTaskId && focusTasks.some((task) => task.id === focusedTaskId)) return focusedTaskId
    return focusTasks[0].id
  }, [focusTasks, focusedTaskId])

  const loadDashboard = useCallback(async () => {
    try {
      setState('loading')
      setError('')
      const data = await fetchDashboard()
      setDashboard(data)

      const nextDrafts: ProgressDrafts = {}
      const nextTaskDrafts: TaskDrafts = {}
      data.workspace.task_lists.forEach((list) => {
        nextTaskDrafts[list.id] = { title: '', estimate: '' }
        list.tasks.forEach((task) => {
          nextDrafts[task.id] = task.progress_percent
        })
      })
      setProgressDrafts(nextDrafts)
      setTaskDrafts(nextTaskDrafts)
      setState('ready')
    } catch {
      setState('error')
      setError('Could not load dashboard. The local Focilo service is unavailable.')
    }
  }, [])

  useEffect(() => {
    const frame = requestAnimationFrame(() => {
      void loadDashboard()
    })

    return () => cancelAnimationFrame(frame)
  }, [loadDashboard])

  const closeComposer = useCallback(() => {
    setIsComposerOpen(false)
    setPendingDelete(null)
    composerTriggerRef.current?.focus()
  }, [])

  const openComposer = useCallback(() => {
    setIsComposerOpen(true)
  }, [])

  useEffect(() => {
    function handleGlobalKeydown(event: KeyboardEvent) {
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'n') {
        event.preventDefault()
        openComposer()
      }
    }

    window.addEventListener('keydown', handleGlobalKeydown)
    return () => window.removeEventListener('keydown', handleGlobalKeydown)
  }, [openComposer])

  useEffect(() => {
    if (!isComposerOpen) {
      document.body.style.removeProperty('overflow')
      return
    }

    document.body.style.setProperty('overflow', 'hidden')
    const frame = window.requestAnimationFrame(() => {
      composerFirstInputRef.current?.focus()
    })

    function handleComposerKeydown(event: KeyboardEvent) {
      if (event.key === 'Escape') {
        event.preventDefault()
        closeComposer()
        return
      }

      if (event.key !== 'Tab') return

      const container = composerRef.current
      if (!container) return

      const focusable = Array.from(
        container.querySelectorAll<HTMLElement>(
          'button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled])',
        ),
      ).filter((element) => element.offsetParent !== null)

      if (focusable.length === 0) return

      const first = focusable[0]
      const last = focusable[focusable.length - 1]
      const active = document.activeElement

      if (event.shiftKey && active === first) {
        event.preventDefault()
        last.focus()
      } else if (!event.shiftKey && active === last) {
        event.preventDefault()
        first.focus()
      }
    }

    window.addEventListener('keydown', handleComposerKeydown)
    return () => {
      document.body.style.removeProperty('overflow')
      window.cancelAnimationFrame(frame)
      window.removeEventListener('keydown', handleComposerKeydown)
    }
  }, [closeComposer, isComposerOpen])

  async function handleCreateTask(listId: number, event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const draft = taskDrafts[listId] ?? INITIAL_TASK_DRAFT
    const title = draft.title.trim()
    const estimateValue = draft.estimate.trim()
    if (!title) return
    const parsedEstimate = Number(estimateValue) || 0
    const estimate = estimateValue === '' ? undefined : clamp(parsedEstimate, MIN_ESTIMATE, MAX_ESTIMATE)

    try {
      await createTask({
        task_list_id: listId,
        title,
        priority: 3,
        progress_percent: 0,
        estimate_minutes: estimate,
      })
      setTaskDrafts((prev) => ({ ...prev, [listId]: INITIAL_TASK_DRAFT }))
      closeComposer()
      await loadDashboard()
    } catch {
      setError('Task creation failed.')
    }
  }

  async function handleSaveProgress(taskId: number) {
    const draft = progressDrafts[taskId]
    const normalized = clamp(Number.isFinite(draft) ? Math.round(draft) : 0, 0, 100)

    try {
      await updateTask(taskId, { progress_percent: normalized })
      await loadDashboard()
    } catch {
      setError('Could not update progress.')
    }
  }

  async function handleDeleteTask(taskId: number) {
    try {
      await deleteTask(taskId)
      setPendingDelete(null)
      await loadDashboard()
    } catch {
      setError('Could not delete task.')
    }
  }

  async function handleQuickProgress(taskId: number, progressValue: number) {
    const normalized = clamp(Math.round(progressValue), 0, 100)
    setProgressDrafts((prev) => ({ ...prev, [taskId]: normalized }))
    try {
      await updateTask(taskId, { progress_percent: normalized })
      await loadDashboard()
    } catch {
      setError('Could not update progress.')
    }
  }

  async function handleFocusSessionComplete(minutes: number) {
    try {
      await recordFocusSession(minutes)
      await loadDashboard()
    } catch {
      setError('Could not record focus session.')
    }
  }

  async function handleMoveTask(task: Task, targetListId: number, targetIndex: number) {
    const targetList = listMap.get(targetListId)
    if (!targetList) return

    const adjustedIndex =
      task.task_list_id === targetListId && task.position - 1 < targetIndex ? Math.max(0, targetIndex - 1) : targetIndex

    let nextProgress = task.progress_percent
    if (isShippedList(targetList)) {
      nextProgress = 100
    } else if (task.progress_percent >= 100) {
      nextProgress = reopenedProgressForList(targetList)
    }

    try {
      await updateTask(task.id, {
        task_list_id: targetListId,
        position: adjustedIndex + 1,
        progress_percent: nextProgress,
      })
      setDropMarker(null)
      setDragState(null)
      await loadDashboard()
    } catch {
      setError('Could not move task.')
    }
  }

  async function handleMoveTaskLeft(task: Task) {
    const currentListIndex = boardLists.findIndex((list) => list.id === task.task_list_id)
    if (currentListIndex <= 0) return
    const targetList = boardLists[currentListIndex - 1]
    const targetIndex = Math.min(task.position - 1, targetList.tasks.length)
    await handleMoveTask(task, targetList.id, targetIndex)
  }

  async function handleMoveTaskRight(task: Task) {
    const currentListIndex = boardLists.findIndex((list) => list.id === task.task_list_id)
    if (currentListIndex < 0 || currentListIndex >= boardLists.length - 1) return
    const targetList = boardLists[currentListIndex + 1]
    const targetIndex = Math.min(task.position - 1, targetList.tasks.length)
    await handleMoveTask(task, targetList.id, targetIndex)
  }

  async function handleMoveTaskUp(task: Task) {
    if (task.position <= 1) return
    await handleMoveTask(task, task.task_list_id, task.position - 2)
  }

  async function handleMoveTaskDown(task: Task) {
    const currentList = listMap.get(task.task_list_id)
    if (!currentList || task.position >= currentList.tasks.length) return
    await handleMoveTask(task, task.task_list_id, task.position + 1)
  }

  return (
    <div className={`app-shell ${isComposerOpen ? 'modal-open' : ''}`}>
      <div className="ambient ambient-a" />
      <div className="ambient ambient-b" />

      {isComposerOpen && (
        <button type="button" className="modal-backdrop" aria-label="Close add task dialog" onClick={closeComposer} />
      )}

      <header className="topbar glass" aria-hidden={isComposerOpen}>
        <div className="topbar-brand">
          <p className="brand-word">Focilo</p>
          <h1>Structured execution for focused teams.</h1>
          <p className="subheadline">
            Plan deliberately, work with intention, and convert priorities into measurable outcomes.
          </p>
        </div>
        <div className="topbar-side">
          <div className="progress-wrap">
            <span>Daily completion</span>
            <div className="progress-track">
              <div className="progress-fill" style={{ width: `${progress}%` }} />
            </div>
            <strong>{progress}%</strong>
            {dashboard && (
              <p className="progress-meta">
                {dashboard.kpis.tasks_done}/{dashboard.kpis.tasks_total} finished
              </p>
            )}
          </div>
          <div className="topbar-actions">
            <button
              type="button"
              onClick={openComposer}
              className="composer-open-btn"
              ref={composerTriggerRef}
              aria-haspopup="dialog"
              aria-expanded={isComposerOpen}
            >
              <span>Add Task</span>
            </button>
            <span className="composer-shortcut" aria-hidden="true">
              Ctrl/Cmd+N
            </span>
          </div>
        </div>
      </header>
      <div className="topbar-spacer" aria-hidden="true" />

      {state === 'loading' && <p className="status">Loading workspace...</p>}
      {state === 'error' && <p className="status error">{error}</p>}

      {dashboard && (
        <>
        <div className="dashboard-stack" aria-hidden={isComposerOpen}>
          <section className="kpi-grid">
            <article className="kpi glass stagger-1">
              <div className="kpi-meta">
                <Sparkles size={18} />
                <span>Total tasks</span>
              </div>
              <strong>{dashboard.kpis.tasks_total}</strong>
            </article>
            <article className="kpi glass stagger-2">
              <div className="kpi-meta">
                <CheckCircle2 size={18} />
                <span>Finished</span>
              </div>
              <strong>{dashboard.kpis.tasks_done}</strong>
            </article>
            <article className="kpi glass stagger-3">
              <div className="kpi-meta">
                <Target size={18} />
                <span>Due today</span>
              </div>
              <strong>{dashboard.kpis.tasks_due_today}</strong>
            </article>
            <article className="kpi glass stagger-4">
              <div className="kpi-meta">
                <Flame size={18} />
                <span>Focus minutes</span>
              </div>
              <strong>{dashboard.kpis.focus_minutes_today}</strong>
            </article>
          </section>

          <section className="daily-recap glass">
            <h3>Daily recap</h3>
            <div className="recap-grid">
              <article className="recap-item">
                <span>Planned vs shipped</span>
                <strong>
                  {dashboard.kpis.tasks_done}/{dashboard.kpis.tasks_total}
                </strong>
                <small>{progress}% shipped today</small>
              </article>
              <article className="recap-item">
                <span>Focus minutes</span>
                <strong>{dashboard.kpis.focus_minutes_today}</strong>
                <small>Total deep-work minutes logged</small>
              </article>
              <article className="recap-item">
                <span>Carry-over tasks</span>
                <strong>{Math.max(0, dashboard.kpis.tasks_total - dashboard.kpis.tasks_done)}</strong>
                <small>Tasks still open for next session</small>
              </article>
            </div>
          </section>

          <section className="board">
            {boardLists.map((list, idx) => (
              <ListColumn
                key={list.id}
                list={list}
                idx={idx}
                totalLists={boardLists.length}
                progressDrafts={progressDrafts}
                focusedTaskId={activeFocusedTaskId}
                timerRunning={timerRunning}
                pendingDelete={pendingDelete}
                onDraftProgress={(taskId, value) =>
                  setProgressDrafts((prev) => ({
                    ...prev,
                    [taskId]: value,
                  }))
                }
                onSaveProgress={handleSaveProgress}
                onQuickProgress={handleQuickProgress}
                onConfirmDelete={handleDeleteTask}
                onRequestDelete={(taskId, title) => setPendingDelete({ taskId, title })}
                onCancelDelete={() => setPendingDelete(null)}
                dragState={dragState}
                dropMarker={dropMarker}
                onDragStart={(task) => {
                  setPendingDelete(null)
                  setDragState({ task })
                }}
                onDragEnd={() => {
                  setDragState(null)
                  setDropMarker(null)
                }}
                onDragTargetChange={(listId, index) => setDropMarker({ listId, index })}
                onClearDragTarget={() => setDropMarker(null)}
                onMoveTask={handleMoveTask}
                onMoveTaskLeft={handleMoveTaskLeft}
                onMoveTaskRight={handleMoveTaskRight}
                onMoveTaskUp={handleMoveTaskUp}
                onMoveTaskDown={handleMoveTaskDown}
              />
            ))}
          </section>

          <PomodoroTimer
            focusTasks={focusTasks}
            focusedTaskId={activeFocusedTaskId}
            onFocusedTaskChange={setFocusedTaskId}
            onRunStateChange={setTimerRunning}
            onFocusSessionComplete={handleFocusSessionComplete}
          />
        </div>
        {isComposerOpen && (
          <section
            className="composer composer-floating glass"
            role="dialog"
            aria-modal="true"
            aria-labelledby="composer-title"
            ref={composerRef}
          >
            <div className="composer-head">
              <label id="composer-title">Drop your next move</label>
              <button type="button" className="composer-close-icon" onClick={closeComposer} aria-label="Close add task dialog">
                ×
              </button>
            </div>
            <p className="composer-guide">1. Add task ---&gt; 2. Drag it into focus ---&gt; 3. Ship it with a 100% finish</p>
            <div className="composer-stack">
              {composerLists.map((list, index) => (
                <form key={list.id} onSubmit={(event) => handleCreateTask(list.id, event)} className="composer-row">
                  <span className="list-pill">{list.name}</span>
                  <input
                    ref={index === 0 ? composerFirstInputRef : undefined}
                    value={taskDrafts[list.id]?.title ?? ''}
                    onChange={(event) =>
                      setTaskDrafts((prev) => ({
                        ...prev,
                        [list.id]: {
                          title: event.target.value,
                          estimate: prev[list.id]?.estimate ?? '',
                        },
                      }))
                    }
                    placeholder={`Add a task for ${list.name}`}
                  />
                  <input
                    type="number"
                    min={5}
                    max={480}
                    value={taskDrafts[list.id]?.estimate ?? ''}
                    onChange={(event) =>
                      setTaskDrafts((prev) => ({
                        ...prev,
                        [list.id]: {
                          title: prev[list.id]?.title ?? '',
                          estimate: event.target.value,
                        },
                      }))
                    }
                    placeholder="Est. min"
                  />
                  <button type="submit">Add Task</button>
                </form>
              ))}
            </div>
            <div className="composer-footer">
              <button type="button" className="ghost-btn" onClick={closeComposer}>
                Close
              </button>
            </div>
          </section>
        )}
        </>
      )}
    </div>
  )
}

function PomodoroTimer({
  focusTasks,
  focusedTaskId,
  onFocusedTaskChange,
  onRunStateChange,
  onFocusSessionComplete,
}: {
  focusTasks: Task[]
  focusedTaskId: number | null
  onFocusedTaskChange: (taskId: number | null) => void
  onRunStateChange: (isRunning: boolean) => void
  onFocusSessionComplete: (minutes: number) => Promise<void>
}) {
  const [mode, setMode] = useState<'focus' | 'break'>('focus')
  const [isRunning, setIsRunning] = useState(false)
  const [secondsLeft, setSecondsLeft] = useState(25 * 60)
  const [alarmSrc, setAlarmSrc] = useState('')
  const [alarmName, setAlarmName] = useState('Default beep')
  const [volume, setVolume] = useState(0.7)
  const [isMuted, setIsMuted] = useState(false)
  const audioRef = useRef<HTMLAudioElement | null>(null)
  const objectUrlRef = useRef<string | null>(null)

  const playAlarm = useCallback(async () => {
    if (isMuted) return

    const audioEl = audioRef.current
    if (audioEl && alarmSrc) {
      try {
        audioEl.currentTime = 0
        audioEl.volume = volume
        await audioEl.play()
        return
      } catch {
        // fall through to default beep
      }
    }

    const context = new window.AudioContext()
    const oscillator = context.createOscillator()
    const gainNode = context.createGain()
    oscillator.type = 'triangle'
    oscillator.frequency.value = 880
    gainNode.gain.value = Math.max(0.05, volume * 0.15)
    oscillator.connect(gainNode)
    gainNode.connect(context.destination)
    oscillator.start()
    oscillator.stop(context.currentTime + 0.35)
  }, [alarmSrc, isMuted, volume])

  useEffect(() => {
    if (!isRunning) return

    const interval = window.setInterval(() => {
      setSecondsLeft((prev) => {
        if (prev <= 1) {
          setIsRunning(false)
          if (mode === 'focus') {
            void onFocusSessionComplete(25)
          }
          void playAlarm()
          window.clearInterval(interval)
          return 0
        }
        return prev - 1
      })
    }, 1000)

    return () => window.clearInterval(interval)
  }, [isRunning, mode, onFocusSessionComplete, playAlarm])

  useEffect(() => {
    onRunStateChange(isRunning)
  }, [isRunning, onRunStateChange])

  useEffect(() => {
    return () => {
      if (objectUrlRef.current) {
        URL.revokeObjectURL(objectUrlRef.current)
      }
    }
  }, [])

  function formatTime(totalSeconds: number) {
    const mm = String(Math.floor(totalSeconds / 60)).padStart(2, '0')
    const ss = String(totalSeconds % 60).padStart(2, '0')
    return `${mm}:${ss}`
  }

  function switchMode(nextMode: 'focus' | 'break') {
    setMode(nextMode)
    setIsRunning(false)
    setSecondsLeft(nextMode === 'focus' ? 25 * 60 : 5 * 60)
  }

  function resetTimer() {
    setIsRunning(false)
    setSecondsLeft(mode === 'focus' ? 25 * 60 : 5 * 60)
  }

  function handleFileChange(event: React.ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0]
    if (!file) return

    if (objectUrlRef.current) {
      URL.revokeObjectURL(objectUrlRef.current)
    }

    const nextUrl = URL.createObjectURL(file)
    objectUrlRef.current = nextUrl
    setAlarmSrc(nextUrl)
    setAlarmName(file.name)
  }

  return (
    <div className="pomodoro-stack">
      <section className="pomodoro-card glass">
        <p className="eyebrow">Pomodoro Timer</p>
        <h3>{mode === 'focus' ? 'Focus Sprint' : 'Break Reset'}</h3>
        <p className={`timer-state ${isRunning ? 'running' : 'paused'}`}>
          {isRunning ? 'Running' : 'Paused'} · Next {mode === 'focus' ? 'break' : 'focus'} in {formatTime(secondsLeft)}
        </p>
        <div className="timer-focus-picker">
          <label htmlFor="focus-task">Current focus task</label>
          <select
            id="focus-task"
            value={focusedTaskId ?? ''}
            onChange={(event) => onFocusedTaskChange(event.target.value ? Number(event.target.value) : null)}
          >
            {focusTasks.length === 0 && <option value="">Move a task into In Focus to run a sprint</option>}
            {focusTasks.map((task) => (
              <option key={task.id} value={task.id}>
                {task.title}
              </option>
            ))}
          </select>
        </div>
        <div className="timer-display">
          <p className="timer-value">{formatTime(secondsLeft)}</p>
        </div>
        <div className="timer-actions">
          <button className="ghost-btn" onClick={() => switchMode('focus')} type="button">
            Focus 25
          </button>
          <button className="ghost-btn" onClick={() => switchMode('break')} type="button">
            Break 5
          </button>
          <button onClick={() => setIsRunning((value) => !value)} type="button">
            {isRunning ? 'Pause' : 'Start'}
          </button>
          <button className="ghost-btn" onClick={resetTimer} type="button">
            Reset
          </button>
        </div>
      </section>

      <section className="alarm-card glass">
        <p className="eyebrow">Alarm</p>
        <div className="alarm-controls">
          <label className="alarm-upload">
            Alarm sound file
            <input type="file" accept="audio/*" onChange={handleFileChange} />
          </label>
          <p className="alarm-meta">Current: {alarmName}</p>
          <div className="alarm-row">
            <label htmlFor="alarm-volume">Volume</label>
            <input
              id="alarm-volume"
              type="range"
              min={0}
              max={1}
              step={0.05}
              value={volume}
              onChange={(event) => setVolume(Number(event.target.value))}
            />
            <button className="ghost-btn" onClick={() => setIsMuted((value) => !value)} type="button">
              {isMuted ? 'Unmute' : 'Mute'}
            </button>
            <button className="ghost-btn" onClick={() => void playAlarm()} type="button">
              Test Sound
            </button>
          </div>
        </div>
      </section>
      <audio ref={audioRef} src={alarmSrc} preload="auto" />
    </div>
  )
}

function ListColumn({
  list,
  idx,
  totalLists,
  progressDrafts,
  focusedTaskId,
  timerRunning,
  pendingDelete,
  dragState,
  dropMarker,
  onDraftProgress,
  onSaveProgress,
  onQuickProgress,
  onConfirmDelete,
  onRequestDelete,
  onCancelDelete,
  onDragStart,
  onDragEnd,
  onDragTargetChange,
  onClearDragTarget,
  onMoveTask,
  onMoveTaskLeft,
  onMoveTaskRight,
  onMoveTaskUp,
  onMoveTaskDown,
}: {
  list: TaskList
  idx: number
  totalLists: number
  progressDrafts: ProgressDrafts
  focusedTaskId: number | null
  timerRunning: boolean
  pendingDelete: DeleteState
  dragState: DragState
  dropMarker: DropMarker
  onDraftProgress: (taskId: number, value: number) => void
  onSaveProgress: (taskId: number) => Promise<void>
  onQuickProgress: (taskId: number, progressValue: number) => Promise<void>
  onConfirmDelete: (taskId: number) => Promise<void>
  onRequestDelete: (taskId: number, title: string) => void
  onCancelDelete: () => void
  onDragStart: (task: Task) => void
  onDragEnd: () => void
  onDragTargetChange: (listId: number, index: number) => void
  onClearDragTarget: () => void
  onMoveTask: (task: Task, targetListId: number, targetIndex: number) => Promise<void>
  onMoveTaskLeft: (task: Task) => Promise<void>
  onMoveTaskRight: (task: Task) => Promise<void>
  onMoveTaskUp: (task: Task) => Promise<void>
  onMoveTaskDown: (task: Task) => Promise<void>
}) {
  const doneCount = list.tasks.filter((task) => task.status === 'done').length
  const listProgress = list.tasks.length === 0 ? 0 : Math.round((doneCount / list.tasks.length) * 100)
  const isDragOverColumnEnd = dropMarker?.listId === list.id && dropMarker.index === list.tasks.length
  const canMoveLeft = idx > 0
  const canMoveRight = idx < totalLists - 1

  function statusLabel(task: Task) {
    if (task.progress_percent >= 100) return 'Done'
    if (task.progress_percent > 0) return 'In Progress'
    return 'Todo'
  }

  return (
    <article
      className={`column glass stagger-${Math.min(idx + 1, 4)} ${dragState ? 'column-drag-active' : ''}`}
      onDragOver={(event) => {
        if (!dragState) return
        event.preventDefault()
        if (list.tasks.length === 0) {
          onDragTargetChange(list.id, 0)
        }
      }}
      onDragLeave={(event) => {
        if (event.currentTarget === event.target) {
          onClearDragTarget()
        }
      }}
      onDrop={(event) => {
        if (!dragState) return
        event.preventDefault()
        void onMoveTask(dragState.task, list.id, list.tasks.length)
      }}
    >
      <header>
        <h2>{list.name}</h2>
        <span>{doneCount}/{list.tasks.length} done</span>
      </header>
      <div className="list-progress-track">
        <div className="list-progress-fill" style={{ width: `${listProgress}%` }} />
      </div>
      <p className="list-progress-label">{listProgress}% complete</p>

      <div className="task-stack">
        {list.tasks.map((task, index) => {
          const isDone = task.progress_percent >= 100
          const isActiveFocus = timerRunning && focusedTaskId === task.id
          const isDeletePending = pendingDelete?.taskId === task.id
          const isDraggedTask = dragState?.task.id === task.id
          const showDropBefore = dropMarker?.listId === list.id && dropMarker.index === index
          return (
            <div key={task.id} className="task-slot">
              {showDropBefore && <div className="drop-indicator" aria-hidden="true" />}
              <div
                className={`task-card ${isDone ? 'done' : ''} ${isActiveFocus ? 'active-focus' : ''} ${isDraggedTask ? 'dragging' : ''}`}
                onDragOver={(event) => {
                  if (!dragState || dragState.task.id === task.id) return
                  event.preventDefault()
                  event.stopPropagation()
                  onDragTargetChange(list.id, index)
                }}
                onDrop={(event) => {
                  if (!dragState || dragState.task.id === task.id) return
                  event.preventDefault()
                  event.stopPropagation()
                  void onMoveTask(dragState.task, list.id, index)
                }}
              >
                <div className="task-main">
                  <div className="task-title-row">
                    <button
                      className="drag-handle"
                      type="button"
                      draggable
                      tabIndex={-1}
                      aria-label={`Drag ${task.title}`}
                      onDragStart={(event) => {
                        event.dataTransfer.effectAllowed = 'move'
                        event.dataTransfer.setData('text/plain', String(task.id))
                        onDragStart(task)
                      }}
                      onDragEnd={onDragEnd}
                    >
                      ⋮⋮
                    </button>
                    <p>{task.title}</p>
                  </div>
                  <span className={`task-status status-${task.status}`}>{statusLabel(task)}</span>
                  <small>
                    <Clock3 size={14} />
                    {task.estimate_minutes ? `${task.estimate_minutes} min` : 'No estimate'}
                  </small>
                </div>

                <div className="task-actions">
                  <div className="task-move-controls" aria-label={`Move ${task.title}`}>
                    <button
                      className="ghost-btn move-btn"
                      type="button"
                      onClick={() => void onMoveTaskLeft(task)}
                      disabled={!canMoveLeft}
                      aria-label={`Move ${task.title} to the previous lane`}
                      title="Move left"
                    >
                      ←
                    </button>
                    <button
                      className="ghost-btn move-btn"
                      type="button"
                      onClick={() => void onMoveTaskUp(task)}
                      disabled={task.position <= 1}
                      aria-label={`Move ${task.title} up in ${list.name}`}
                      title="Move up"
                    >
                      ↑
                    </button>
                    <button
                      className="ghost-btn move-btn"
                      type="button"
                      onClick={() => void onMoveTaskDown(task)}
                      disabled={task.position >= list.tasks.length}
                      aria-label={`Move ${task.title} down in ${list.name}`}
                      title="Move down"
                    >
                      ↓
                    </button>
                    <button
                      className="ghost-btn move-btn"
                      type="button"
                      onClick={() => void onMoveTaskRight(task)}
                      disabled={!canMoveRight}
                      aria-label={`Move ${task.title} to the next lane`}
                      title="Move right"
                    >
                      →
                    </button>
                  </div>
                  <div className="progress-presets">
                    {[0, 25, 50, 75, 100].map((value) => (
                      <button
                        key={value}
                        className="ghost-btn preset-btn"
                        onClick={() => onQuickProgress(task.id, value)}
                        type="button"
                      >
                        {value}%
                      </button>
                    ))}
                  </div>
                  <div className="progress-editor">
                    <input
                      type="number"
                      min={0}
                      max={100}
                      value={progressDrafts[task.id] ?? task.progress_percent}
                      onChange={(event) => onDraftProgress(task.id, Number(event.target.value))}
                    />
                    <span>%</span>
                    <button className="ghost-btn" onClick={() => onSaveProgress(task.id)} type="button">
                      Save
                    </button>
                  </div>
                  {isDeletePending ? (
                    <div className="delete-confirm" role="alert">
                      <span>Delete “{pendingDelete?.title}”?</span>
                      <div className="delete-confirm-actions">
                        <button className="danger-btn" onClick={() => onConfirmDelete(task.id)} type="button">
                          Confirm delete
                        </button>
                        <button className="ghost-btn" onClick={onCancelDelete} type="button">
                          Cancel
                        </button>
                      </div>
                    </div>
                  ) : (
                    <button
                      className="danger-btn"
                      onClick={() => onRequestDelete(task.id, task.title)}
                      type="button"
                      aria-label={`Delete ${task.title}`}
                      title="Delete task"
                    >
                      <Trash2 size={14} />
                    </button>
                  )}
                </div>
              </div>
            </div>
          )
        })}

        {isDragOverColumnEnd && <div className="drop-indicator" aria-hidden="true" />}

        {list.tasks.length === 0 && (
          <p className="empty">
            {dragState ? 'Drop a card here to move it into this lane.' : 'No tasks here yet. Open Add Task with Ctrl/Cmd+N to create one.'}
          </p>
        )}
      </div>
    </article>
  )
}

export default App
