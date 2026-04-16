export type TaskStatus = 'todo' | 'in_progress' | 'done'

export interface Task {
  id: number
  task_list_id: number
  position: number
  title: string
  notes: string | null
  status: TaskStatus
  progress_percent: number
  priority: number
  estimate_minutes: number | null
  due_at: string | null
  completed_at: string | null
  created_at: string
  updated_at: string
}

export interface TaskList {
  id: number
  workspace_id: number
  name: string
  position: number
  tasks: Task[]
}

export interface Workspace {
  id: number
  owner_user_id: number
  name: string
  slug: string
  theme: string
  task_lists: TaskList[]
}

export interface Kpis {
  tasks_total: number
  tasks_done: number
  tasks_due_today: number
  focus_minutes_today: number
}

export interface DashboardResponse {
  workspace: Workspace
  kpis: Kpis
}
