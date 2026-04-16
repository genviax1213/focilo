import axios from 'axios'
import type { DashboardResponse, Task } from './types'

const client = axios.create({
  baseURL: import.meta.env.VITE_API_BASE_URL ?? '/api',
  timeout: 10000,
})

export async function fetchDashboard(): Promise<DashboardResponse> {
  const { data } = await client.get<DashboardResponse>('/v1/dashboard')
  return data
}

export async function createTask(payload: {
  task_list_id: number
  title: string
  notes?: string
  priority?: number
  estimate_minutes?: number
  due_at?: string
  progress_percent?: number
}): Promise<Task> {
  const { data } = await client.post<Task>('/v1/tasks', payload)
  return data
}

export async function updateTask(
  taskId: number,
  payload: { progress_percent?: number; task_list_id?: number; position?: number },
): Promise<Task> {
  const { data } = await client.patch<Task>(`/v1/tasks/${taskId}`, payload)
  return data
}

export async function deleteTask(taskId: number): Promise<void> {
  await client.delete(`/v1/tasks/${taskId}`)
}

export async function recordFocusSession(minutes: number): Promise<void> {
  await client.post('/v1/focus-sessions', { minutes })
}
