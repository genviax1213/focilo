use std::net::{SocketAddr, TcpListener};
use std::path::PathBuf;

use axum::extract::{Path, State};
use axum::http::{header, HeaderValue, Method, StatusCode};
use axum::routing::{get, patch, post};
use axum::{Json, Router};
use chrono::Utc;
use rusqlite::{params, Connection};
use serde::{Deserialize, Serialize};
use tauri::Manager;
use tower_http::cors::CorsLayer;

const API_ADDR: &str = "127.0.0.1:18431";
const DEV_FRONTEND_ORIGIN: &str = "http://localhost:5173";
const DEV_FRONTEND_ALT_ORIGIN: &str = "http://127.0.0.1:5173";
const TAURI_ORIGIN: &str = "tauri://localhost";
const TAURI_HTTP_ORIGIN: &str = "http://tauri.localhost";
const TAURI_HTTPS_ORIGIN: &str = "https://tauri.localhost";

#[derive(Clone)]
struct ApiState {
    db_path: PathBuf,
}

#[derive(Serialize)]
struct DashboardResponse {
    workspace: Workspace,
    kpis: Kpis,
}

#[derive(Serialize)]
struct Workspace {
    id: i64,
    owner_user_id: i64,
    name: String,
    slug: String,
    theme: String,
    task_lists: Vec<TaskList>,
}

#[derive(Serialize)]
struct TaskList {
    id: i64,
    workspace_id: i64,
    name: String,
    position: i64,
    tasks: Vec<TaskItem>,
}

#[derive(Serialize)]
struct Kpis {
    tasks_total: i64,
    tasks_done: i64,
    tasks_due_today: i64,
    focus_minutes_today: i64,
}

#[derive(Serialize)]
struct TaskItem {
    id: i64,
    task_list_id: i64,
    position: i64,
    title: String,
    notes: Option<String>,
    status: String,
    progress_percent: i64,
    priority: i64,
    estimate_minutes: Option<i64>,
    due_at: Option<String>,
    completed_at: Option<String>,
    created_at: String,
    updated_at: String,
}

#[derive(Deserialize)]
struct CreateTaskPayload {
    task_list_id: i64,
    title: String,
    notes: Option<String>,
    priority: Option<i64>,
    estimate_minutes: Option<i64>,
    due_at: Option<String>,
    progress_percent: Option<i64>,
}

#[derive(Deserialize)]
struct UpdateTaskPayload {
    progress_percent: Option<i64>,
    task_list_id: Option<i64>,
    position: Option<i64>,
}

#[derive(Deserialize)]
struct CreateFocusSessionPayload {
    minutes: i64,
}

fn with_conn<T>(
    db_path: &PathBuf,
    f: impl FnOnce(&mut Connection) -> Result<T, String>,
) -> Result<T, String> {
    let mut conn = Connection::open(db_path).map_err(|e| format!("db open error: {e}"))?;
    f(&mut conn)
}

fn normalize_status(progress: i64) -> &'static str {
    if progress >= 100 {
        "done"
    } else if progress > 0 {
        "in_progress"
    } else {
        "todo"
    }
}

fn local_api_cors() -> Result<CorsLayer, String> {
    let allow_origins = [
        HeaderValue::from_str(DEV_FRONTEND_ORIGIN)
            .map_err(|e| format!("invalid dev origin: {e}"))?,
        HeaderValue::from_str(DEV_FRONTEND_ALT_ORIGIN)
            .map_err(|e| format!("invalid dev alt origin: {e}"))?,
        HeaderValue::from_str(TAURI_ORIGIN).map_err(|e| format!("invalid tauri origin: {e}"))?,
        HeaderValue::from_str(TAURI_HTTP_ORIGIN)
            .map_err(|e| format!("invalid tauri http origin: {e}"))?,
        HeaderValue::from_str(TAURI_HTTPS_ORIGIN)
            .map_err(|e| format!("invalid tauri https origin: {e}"))?,
    ];

    Ok(CorsLayer::new()
        .allow_origin(allow_origins)
        .allow_methods([Method::GET, Method::POST, Method::PATCH, Method::DELETE])
        .allow_headers([header::CONTENT_TYPE]))
}

fn validate_estimate_minutes(estimate_minutes: Option<i64>) -> Result<(), String> {
    if let Some(minutes) = estimate_minutes {
        if !(5..=480).contains(&minutes) {
            return Err("estimate_minutes must be between 5 and 480".to_string());
        }
    }

    Ok(())
}

fn list_id_by_name(conn: &Connection, name: &str) -> Result<Option<i64>, String> {
    conn.query_row(
        "SELECT id FROM task_lists WHERE workspace_id = 1 AND lower(name) = lower(?) LIMIT 1",
        params![name],
        |row| row.get(0),
    )
    .map(Some)
    .or_else(|e| match e {
        rusqlite::Error::QueryReturnedNoRows => Ok(None),
        _ => Err(format!("list lookup error for {name}: {e}")),
    })
}

fn task_list_exists(conn: &Connection, task_list_id: i64) -> Result<bool, String> {
    let count: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM task_lists WHERE workspace_id = 1 AND id = ?",
            params![task_list_id],
            |row| row.get(0),
        )
        .map_err(|e| format!("task list existence check failed: {e}"))?;
    Ok(count > 0)
}

fn normalize_task_list_id(
    conn: &Connection,
    requested_list_id: i64,
    progress: i64,
) -> Result<i64, String> {
    if !task_list_exists(conn, requested_list_id)? {
        return Err("invalid task_list_id".to_string());
    }

    if progress >= 100 {
        if let Some(shipped_id) = list_id_by_name(conn, "Shipped")? {
            return Ok(shipped_id);
        }
    }

    Ok(requested_list_id)
}

fn ensure_task_position_column(conn: &Connection) -> Result<(), String> {
    let mut stmt = conn
        .prepare("PRAGMA table_info(tasks)")
        .map_err(|e| format!("task table info error: {e}"))?;
    let columns = stmt
        .query_map([], |row| row.get::<_, String>(1))
        .map_err(|e| format!("task table info query error: {e}"))?
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("task table info row error: {e}"))?;

    if !columns.iter().any(|column| column == "position") {
        conn.execute(
            "ALTER TABLE tasks ADD COLUMN position INTEGER NOT NULL DEFAULT 0",
            [],
        )
        .map_err(|e| format!("add task position column error: {e}"))?;
    }

    Ok(())
}

fn reindex_task_positions(conn: &Connection, task_list_id: i64) -> Result<(), String> {
    let mut stmt = conn
        .prepare("SELECT id FROM tasks WHERE task_list_id = ? ORDER BY position ASC, id ASC")
        .map_err(|e| format!("reindex task stmt error: {e}"))?;
    let task_ids = stmt
        .query_map(params![task_list_id], |row| row.get::<_, i64>(0))
        .map_err(|e| format!("reindex task query error: {e}"))?
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("reindex task row error: {e}"))?;

    for (index, task_id) in task_ids.iter().enumerate() {
        conn.execute(
            "UPDATE tasks SET position = ? WHERE id = ?",
            params![index as i64 + 1, task_id],
        )
        .map_err(|e| format!("reindex task update error: {e}"))?;
    }

    Ok(())
}

fn normalize_all_task_positions(conn: &Connection) -> Result<(), String> {
    let mut stmt = conn
        .prepare("SELECT id FROM task_lists WHERE workspace_id = 1 ORDER BY position ASC")
        .map_err(|e| format!("task list normalize stmt error: {e}"))?;
    let list_ids = stmt
        .query_map([], |row| row.get::<_, i64>(0))
        .map_err(|e| format!("task list normalize query error: {e}"))?
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("task list normalize row error: {e}"))?;

    for list_id in list_ids {
        reindex_task_positions(conn, list_id)?;
    }

    Ok(())
}

fn next_task_position(conn: &Connection, task_list_id: i64) -> Result<i64, String> {
    let position = conn
        .query_row(
            "SELECT COALESCE(MAX(position), 0) + 1 FROM tasks WHERE task_list_id = ?",
            params![task_list_id],
            |row| row.get(0),
        )
        .map_err(|e| format!("next task position error: {e}"))?;
    Ok(position)
}

fn move_task_to_position(
    conn: &Connection,
    task_id: i64,
    target_list_id: i64,
    requested_position: Option<i64>,
) -> Result<i64, String> {
    if !task_list_exists(conn, target_list_id)? {
        return Err("invalid task_list_id".to_string());
    }

    let (current_list_id, _current_position): (i64, i64) = conn
        .query_row(
            "SELECT task_list_id, position FROM tasks WHERE id = ?",
            params![task_id],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .map_err(|e| match e {
            rusqlite::Error::QueryReturnedNoRows => "task not found".to_string(),
            _ => format!("task move lookup error: {e}"),
        })?;

    let mut stmt = conn
        .prepare(
            "SELECT id FROM tasks WHERE task_list_id = ? AND id != ? ORDER BY position ASC, id ASC",
        )
        .map_err(|e| format!("move task stmt error: {e}"))?;
    let mut target_ids = stmt
        .query_map(params![target_list_id, task_id], |row| row.get::<_, i64>(0))
        .map_err(|e| format!("move task query error: {e}"))?
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("move task row error: {e}"))?;

    let insert_index = requested_position
        .map(|position| position.max(1) as usize - 1)
        .unwrap_or(target_ids.len())
        .min(target_ids.len());
    target_ids.insert(insert_index, task_id);

    for (index, id) in target_ids.iter().enumerate() {
        conn.execute(
            "UPDATE tasks SET task_list_id = ?, position = ? WHERE id = ?",
            params![target_list_id, index as i64 + 1, id],
        )
        .map_err(|e| format!("move task update error: {e}"))?;
    }

    if current_list_id != target_list_id {
        reindex_task_positions(conn, current_list_id)?;
    }

    Ok(insert_index as i64 + 1)
}

fn normalized_update_target_list_id(
    conn: &Connection,
    current_list_id: i64,
    progress: i64,
) -> Result<i64, String> {
    if progress >= 100 {
        if let Some(shipped_id) = list_id_by_name(conn, "Shipped")? {
            return Ok(shipped_id);
        }
        return Ok(current_list_id);
    }

    if let Some(shipped_id) = list_id_by_name(conn, "Shipped")? {
        if current_list_id == shipped_id {
            if let Some(in_focus_id) = list_id_by_name(conn, "In Focus")? {
                return Ok(in_focus_id);
            }
        }
    }

    Ok(current_list_id)
}

fn ensure_schema(db_path: &PathBuf) -> Result<(), String> {
    with_conn(db_path, |conn| {
        conn.execute_batch(
            "
            PRAGMA foreign_keys = ON;

            CREATE TABLE IF NOT EXISTS workspaces (
              id INTEGER PRIMARY KEY,
              owner_user_id INTEGER NOT NULL,
              name TEXT NOT NULL,
              slug TEXT NOT NULL,
              theme TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS task_lists (
              id INTEGER PRIMARY KEY,
              workspace_id INTEGER NOT NULL,
              name TEXT NOT NULL,
              position INTEGER NOT NULL,
              FOREIGN KEY(workspace_id) REFERENCES workspaces(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS tasks (
              id INTEGER PRIMARY KEY,
              task_list_id INTEGER NOT NULL,
              position INTEGER NOT NULL DEFAULT 0,
              title TEXT NOT NULL,
              notes TEXT,
              status TEXT NOT NULL,
              progress_percent INTEGER NOT NULL DEFAULT 0,
              priority INTEGER NOT NULL DEFAULT 3,
              estimate_minutes INTEGER,
              due_at TEXT,
              completed_at TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              FOREIGN KEY(task_list_id) REFERENCES task_lists(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS focus_sessions (
              id INTEGER PRIMARY KEY,
              started_at TEXT NOT NULL,
              minutes INTEGER NOT NULL DEFAULT 0
            );
            ",
        )
        .map_err(|e| format!("schema error: {e}"))?;

        ensure_task_position_column(conn)?;

        let workspace_count: i64 = conn
            .query_row("SELECT COUNT(*) FROM workspaces", [], |row| row.get(0))
            .map_err(|e| format!("workspace count error: {e}"))?;

        if workspace_count == 0 {
            conn.execute(
                "INSERT INTO workspaces (id, owner_user_id, name, slug, theme) VALUES (1, 1, 'Focilo Workspace', 'focilo', 'neon-slate')",
                [],
            )
            .map_err(|e| format!("seed workspace error: {e}"))?;

            conn.execute(
                "INSERT INTO task_lists (id, workspace_id, name, position) VALUES (1, 1, 'Command Deck', 1)",
                [],
            )
            .map_err(|e| format!("seed list1 error: {e}"))?;
            conn.execute(
                "INSERT INTO task_lists (id, workspace_id, name, position) VALUES (2, 1, 'In Focus', 2)",
                [],
            )
            .map_err(|e| format!("seed list2 error: {e}"))?;
            conn.execute(
                "INSERT INTO task_lists (id, workspace_id, name, position) VALUES (3, 1, 'Shipped', 3)",
                [],
            )
            .map_err(|e| format!("seed list3 error: {e}"))?;

            let now = Utc::now().to_rfc3339();
            conn.execute(
                "INSERT INTO tasks (task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                params![1_i64, 1_i64, "Programming lessons", Option::<String>::None, "in_progress", 20_i64, 3_i64, 120_i64, Option::<String>::None, Option::<String>::None, now, now],
            )
            .map_err(|e| format!("seed task1 error: {e}"))?;

            let now2 = Utc::now().to_rfc3339();
            conn.execute(
                "INSERT INTO tasks (task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                params![2_i64, 1_i64, "Laravel lesson", Option::<String>::None, "todo", 0_i64, 3_i64, 90_i64, Option::<String>::None, Option::<String>::None, now2, now2],
            )
            .map_err(|e| format!("seed task2 error: {e}"))?;
        }

        normalize_all_task_positions(conn)?;

        Ok(())
    })
}

fn build_dashboard(db_path: &PathBuf) -> Result<DashboardResponse, String> {
    with_conn(db_path, |conn| {
        let workspace = conn
            .query_row(
                "SELECT id, owner_user_id, name, slug, theme FROM workspaces WHERE id = 1",
                [],
                |row| {
                    Ok(Workspace {
                        id: row.get(0)?,
                        owner_user_id: row.get(1)?,
                        name: row.get(2)?,
                        slug: row.get(3)?,
                        theme: row.get(4)?,
                        task_lists: Vec::new(),
                    })
                },
            )
            .map_err(|e| format!("workspace read error: {e}"))?;

        let mut list_stmt = conn
            .prepare("SELECT id, workspace_id, name, position FROM task_lists WHERE workspace_id = 1 ORDER BY position")
            .map_err(|e| format!("list stmt error: {e}"))?;

        let list_rows = list_stmt
            .query_map([], |row| {
                Ok((
                    row.get::<_, i64>(0)?,
                    row.get::<_, i64>(1)?,
                    row.get::<_, String>(2)?,
                    row.get::<_, i64>(3)?,
                ))
            })
            .map_err(|e| format!("list query error: {e}"))?;

        let mut task_lists = Vec::new();
        for list_row in list_rows {
            let (list_id, workspace_id, name, position) =
                list_row.map_err(|e| format!("list row error: {e}"))?;
            let mut task_stmt = conn
                .prepare(
                    "SELECT id, task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at
                     FROM tasks WHERE task_list_id = ? ORDER BY position ASC, id ASC",
                )
                .map_err(|e| format!("task stmt error: {e}"))?;

            let task_rows = task_stmt
                .query_map(params![list_id], |row| {
                    Ok(TaskItem {
                        id: row.get(0)?,
                        task_list_id: row.get(1)?,
                        position: row.get(2)?,
                        title: row.get(3)?,
                        notes: row.get(4)?,
                        status: row.get(5)?,
                        progress_percent: row.get(6)?,
                        priority: row.get(7)?,
                        estimate_minutes: row.get(8)?,
                        due_at: row.get(9)?,
                        completed_at: row.get(10)?,
                        created_at: row.get(11)?,
                        updated_at: row.get(12)?,
                    })
                })
                .map_err(|e| format!("task query error: {e}"))?;

            let tasks = task_rows
                .collect::<Result<Vec<_>, _>>()
                .map_err(|e| format!("task row error: {e}"))?;

            task_lists.push(TaskList {
                id: list_id,
                workspace_id,
                name,
                position,
                tasks,
            });
        }

        let tasks_total: i64 = conn
            .query_row("SELECT COUNT(*) FROM tasks", [], |row| row.get(0))
            .map_err(|e| format!("kpi total error: {e}"))?;

        let tasks_done: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM tasks WHERE progress_percent >= 100",
                [],
                |row| row.get(0),
            )
            .map_err(|e| format!("kpi done error: {e}"))?;

        let today = Utc::now().format("%Y-%m-%d").to_string();
        let tasks_due_today: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM tasks WHERE due_at IS NOT NULL AND substr(due_at, 1, 10) = ?",
                params![today],
                |row| row.get(0),
            )
            .map_err(|e| format!("kpi due today error: {e}"))?;

        let focus_minutes_today: i64 = conn
            .query_row(
                "SELECT COALESCE(SUM(minutes), 0) FROM focus_sessions WHERE substr(started_at, 1, 10) = ?",
                params![Utc::now().format("%Y-%m-%d").to_string()],
                |row| row.get(0),
            )
            .map_err(|e| format!("kpi focus minutes error: {e}"))?;

        Ok(DashboardResponse {
            workspace: Workspace {
                task_lists,
                ..workspace
            },
            kpis: Kpis {
                tasks_total,
                tasks_done,
                tasks_due_today,
                focus_minutes_today,
            },
        })
    })
}

async fn dashboard_handler(
    State(state): State<ApiState>,
) -> Result<Json<DashboardResponse>, (StatusCode, String)> {
    build_dashboard(&state.db_path)
        .map(Json)
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e))
}

async fn create_task_handler(
    State(state): State<ApiState>,
    Json(payload): Json<CreateTaskPayload>,
) -> Result<Json<TaskItem>, (StatusCode, String)> {
    let title = payload.title.trim();
    if title.is_empty() {
        return Err((StatusCode::BAD_REQUEST, "title is required".to_string()));
    }
    if let Err(e) = validate_estimate_minutes(payload.estimate_minutes) {
        return Err((StatusCode::BAD_REQUEST, e));
    }

    with_conn(&state.db_path, |conn| {
        let progress = payload.progress_percent.unwrap_or(0).clamp(0, 100);
        let task_list_id = normalize_task_list_id(conn, payload.task_list_id, progress)?;
        let position = next_task_position(conn, task_list_id)?;
        let status = normalize_status(progress).to_string();
        let completed_at = if progress >= 100 {
            Some(Utc::now().to_rfc3339())
        } else {
            None
        };
        let now = Utc::now().to_rfc3339();

        conn.execute(
            "INSERT INTO tasks (task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            params![
                task_list_id,
                position,
                title,
                payload.notes,
                status,
                progress,
                payload.priority.unwrap_or(3),
                payload.estimate_minutes,
                payload.due_at,
                completed_at,
                now,
                now
            ],
        )
        .map_err(|e| format!("create task error: {e}"))?;

        let task_id = conn.last_insert_rowid();

        conn.query_row(
            "SELECT id, task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at FROM tasks WHERE id = ?",
            params![task_id],
            |row| {
                Ok(TaskItem {
                    id: row.get(0)?,
                    task_list_id: row.get(1)?,
                    position: row.get(2)?,
                    title: row.get(3)?,
                    notes: row.get(4)?,
                    status: row.get(5)?,
                    progress_percent: row.get(6)?,
                    priority: row.get(7)?,
                    estimate_minutes: row.get(8)?,
                    due_at: row.get(9)?,
                    completed_at: row.get(10)?,
                    created_at: row.get(11)?,
                    updated_at: row.get(12)?,
                })
            },
        )
        .map_err(|e| format!("created task fetch error: {e}"))
    })
    .map(Json)
    .map_err(|e| {
        if e == "invalid task_list_id" {
            (StatusCode::BAD_REQUEST, e)
        } else {
            (StatusCode::INTERNAL_SERVER_ERROR, e)
        }
    })
}

async fn update_task_handler(
    Path(task_id): Path<i64>,
    State(state): State<ApiState>,
    Json(payload): Json<UpdateTaskPayload>,
) -> Result<Json<TaskItem>, (StatusCode, String)> {
    if payload.progress_percent.is_none()
        && payload.task_list_id.is_none()
        && payload.position.is_none()
    {
        return Err((
            StatusCode::BAD_REQUEST,
            "one of progress_percent, task_list_id, or position is required".to_string(),
        ));
    }

    with_conn(&state.db_path, |conn| {
        let tx = conn
            .transaction()
            .map_err(|e| format!("update task transaction start error: {e}"))?;

        let (current_list_id, current_progress): (i64, i64) = tx
            .query_row(
                "SELECT task_list_id, progress_percent FROM tasks WHERE id = ?",
                params![task_id],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .map_err(|e| match e {
                rusqlite::Error::QueryReturnedNoRows => "task not found".to_string(),
                _ => format!("task lookup error: {e}"),
            })?;

        let progress = payload.progress_percent.unwrap_or(current_progress).clamp(0, 100);
        let requested_list_id = payload.task_list_id.unwrap_or(current_list_id);
        let next_list_id = if payload.task_list_id.is_some() {
            normalize_task_list_id(&tx, requested_list_id, progress)?
        } else {
            normalized_update_target_list_id(&tx, current_list_id, progress)?
        };

        if payload.task_list_id.is_some() || payload.position.is_some() {
            move_task_to_position(&tx, task_id, next_list_id, payload.position)?;
        } else if next_list_id != current_list_id {
            let next_position = next_task_position(&tx, next_list_id)?;
            move_task_to_position(&tx, task_id, next_list_id, Some(next_position))?;
        }

        let status = normalize_status(progress);
        let completed_at = if progress >= 100 {
            Some(Utc::now().to_rfc3339())
        } else {
            None
        };

        let affected = tx
            .execute(
                "UPDATE tasks SET task_list_id = ?, progress_percent = ?, status = ?, completed_at = ?, updated_at = ? WHERE id = ?",
                params![next_list_id, progress, status, completed_at, Utc::now().to_rfc3339(), task_id],
            )
            .map_err(|e| format!("update task error: {e}"))?;

        if affected == 0 {
            return Err("task not found".to_string());
        }

        let task = tx
            .query_row(
            "SELECT id, task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at FROM tasks WHERE id = ?",
            params![task_id],
            |row| {
                Ok(TaskItem {
                    id: row.get(0)?,
                    task_list_id: row.get(1)?,
                    position: row.get(2)?,
                    title: row.get(3)?,
                    notes: row.get(4)?,
                    status: row.get(5)?,
                    progress_percent: row.get(6)?,
                    priority: row.get(7)?,
                    estimate_minutes: row.get(8)?,
                    due_at: row.get(9)?,
                    completed_at: row.get(10)?,
                    created_at: row.get(11)?,
                    updated_at: row.get(12)?,
                })
            },
        )
        .map_err(|e| format!("updated task fetch error: {e}"))?;

        tx.commit()
            .map_err(|e| format!("update task transaction commit error: {e}"))?;

        Ok(task)
    })
    .map(Json)
    .map_err(|e| {
        if e == "task not found" {
            (StatusCode::NOT_FOUND, e)
        } else if e == "invalid task_list_id" {
            (StatusCode::BAD_REQUEST, e)
        } else {
            (StatusCode::INTERNAL_SERVER_ERROR, e)
        }
    })
}

async fn delete_task_handler(
    Path(task_id): Path<i64>,
    State(state): State<ApiState>,
) -> Result<StatusCode, (StatusCode, String)> {
    with_conn(&state.db_path, |conn| {
        let tx = conn
            .transaction()
            .map_err(|e| format!("delete task transaction start error: {e}"))?;

        let task_list_id: i64 = tx
            .query_row(
                "SELECT task_list_id FROM tasks WHERE id = ?",
                params![task_id],
                |row| row.get(0),
            )
            .map_err(|e| match e {
                rusqlite::Error::QueryReturnedNoRows => "task not found".to_string(),
                _ => format!("delete task lookup error: {e}"),
            })?;
        let affected = tx
            .execute("DELETE FROM tasks WHERE id = ?", params![task_id])
            .map_err(|e| format!("delete task error: {e}"))?;

        if affected == 0 {
            return Err("task not found".to_string());
        }

        reindex_task_positions(&tx, task_list_id)?;

        tx.commit()
            .map_err(|e| format!("delete task transaction commit error: {e}"))?;

        Ok(StatusCode::NO_CONTENT)
    })
    .map_err(|e| {
        if e == "task not found" {
            (StatusCode::NOT_FOUND, e)
        } else {
            (StatusCode::INTERNAL_SERVER_ERROR, e)
        }
    })
}

async fn create_focus_session_handler(
    State(state): State<ApiState>,
    Json(payload): Json<CreateFocusSessionPayload>,
) -> Result<StatusCode, (StatusCode, String)> {
    let minutes = payload.minutes.clamp(0, 240);
    if minutes == 0 {
        return Err((
            StatusCode::BAD_REQUEST,
            "minutes must be greater than zero".to_string(),
        ));
    }

    with_conn(&state.db_path, |conn| {
        conn.execute(
            "INSERT INTO focus_sessions (started_at, minutes) VALUES (?, ?)",
            params![Utc::now().to_rfc3339(), minutes],
        )
        .map_err(|e| format!("create focus session error: {e}"))?;
        Ok(StatusCode::CREATED)
    })
    .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e))
}

fn bind_api_listener() -> Result<TcpListener, String> {
    let addr: SocketAddr = API_ADDR
        .parse()
        .map_err(|e| format!("invalid api address: {e}"))?;
    TcpListener::bind(addr).map_err(|e| format!("failed to bind local api on {API_ADDR}: {e}"))
}

fn start_api_server(listener: TcpListener, db_path: PathBuf) -> Result<(), String> {
    listener
        .set_nonblocking(true)
        .map_err(|e| format!("failed to configure local api listener: {e}"))?;

    std::thread::spawn(move || {
        let runtime = match tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .build()
        {
            Ok(rt) => rt,
            Err(e) => {
                eprintln!("failed to create runtime: {e}");
                return;
            }
        };

        runtime.block_on(async move {
            let state = ApiState { db_path };
            let cors = match local_api_cors() {
                Ok(cors) => cors,
                Err(e) => {
                    eprintln!("failed to configure local api cors: {e}");
                    return;
                }
            };
            let app = Router::new()
                .route("/api/v1/dashboard", get(dashboard_handler))
                .route("/api/v1/tasks", post(create_task_handler))
                .route(
                    "/api/v1/tasks/{id}",
                    patch(update_task_handler).delete(delete_task_handler),
                )
                .route("/api/v1/focus-sessions", post(create_focus_session_handler))
                .with_state(state)
                .layer(cors);

            let listener = match tokio::net::TcpListener::from_std(listener) {
                Ok(l) => l,
                Err(e) => {
                    eprintln!("failed to adopt pre-bound local api listener: {e}");
                    return;
                }
            };

            if let Err(e) = axum::serve(listener, app).await {
                eprintln!("api server error: {e}");
            }
        });
    });

    Ok(())
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .setup(|app| {
            let base = app
                .path()
                .app_local_data_dir()
                .ok()
                .or_else(dirs::data_local_dir)
                .unwrap_or_else(std::env::temp_dir)
                .join("focilo-tauri");

            std::fs::create_dir_all(&base)
                .map_err(|e| format!("failed to create app data dir {}: {e}", base.display()))?;

            let db_path = base.join("focilo.db");
            ensure_schema(&db_path)?;
            let listener = bind_api_listener()?;
            start_api_server(listener, db_path)?;
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}

#[cfg(test)]
mod tests {
    use super::*;
    use rusqlite::Connection;

    fn setup_test_conn() -> Connection {
        let conn = Connection::open_in_memory().expect("in-memory sqlite");
        conn.execute_batch(
            "
            CREATE TABLE workspaces (
              id INTEGER PRIMARY KEY,
              owner_user_id INTEGER NOT NULL,
              name TEXT NOT NULL,
              slug TEXT NOT NULL,
              theme TEXT NOT NULL
            );

            CREATE TABLE task_lists (
              id INTEGER PRIMARY KEY,
              workspace_id INTEGER NOT NULL,
              name TEXT NOT NULL,
              position INTEGER NOT NULL
            );

            CREATE TABLE tasks (
              id INTEGER PRIMARY KEY,
              task_list_id INTEGER NOT NULL,
              position INTEGER NOT NULL DEFAULT 0,
              title TEXT NOT NULL,
              notes TEXT,
              status TEXT NOT NULL,
              progress_percent INTEGER NOT NULL DEFAULT 0,
              priority INTEGER NOT NULL DEFAULT 3,
              estimate_minutes INTEGER,
              due_at TEXT,
              completed_at TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            );

            INSERT INTO workspaces (id, owner_user_id, name, slug, theme)
            VALUES (1, 1, 'Focilo Workspace', 'focilo', 'neon-slate');

            INSERT INTO task_lists (id, workspace_id, name, position) VALUES
              (1, 1, 'Command Deck', 1),
              (2, 1, 'In Focus', 2),
              (3, 1, 'Shipped', 3);
            ",
        )
        .expect("schema");
        conn
    }

    #[test]
    fn normalize_status_uses_expected_ranges() {
        assert_eq!(normalize_status(0), "todo");
        assert_eq!(normalize_status(1), "in_progress");
        assert_eq!(normalize_status(99), "in_progress");
        assert_eq!(normalize_status(100), "done");
        assert_eq!(normalize_status(125), "done");
    }

    #[test]
    fn validate_estimate_minutes_enforces_bounds() {
        assert!(validate_estimate_minutes(None).is_ok());
        assert!(validate_estimate_minutes(Some(5)).is_ok());
        assert!(validate_estimate_minutes(Some(480)).is_ok());
        assert!(validate_estimate_minutes(Some(4)).is_err());
        assert!(validate_estimate_minutes(Some(481)).is_err());
    }

    #[test]
    fn normalize_task_list_id_moves_completed_tasks_to_shipped() {
        let conn = setup_test_conn();
        let result = normalize_task_list_id(&conn, 1, 100).expect("normalized");
        assert_eq!(result, 3);
    }

    #[test]
    fn normalize_task_list_id_rejects_invalid_lists() {
        let conn = setup_test_conn();
        let err = normalize_task_list_id(&conn, 999, 0).expect_err("invalid list should fail");
        assert_eq!(err, "invalid task_list_id");
    }

    #[test]
    fn normalized_update_target_list_id_moves_back_to_focus_when_reopened() {
        let conn = setup_test_conn();
        let result = normalized_update_target_list_id(&conn, 3, 25).expect("normalized");
        assert_eq!(result, 2);
    }

    #[test]
    fn normalized_update_target_list_id_keeps_current_list_when_not_shipped() {
        let conn = setup_test_conn();
        let result = normalized_update_target_list_id(&conn, 1, 25).expect("normalized");
        assert_eq!(result, 1);
    }

    #[test]
    fn move_task_to_position_reorders_within_target_column() {
        let conn = setup_test_conn();
        conn.execute(
            "INSERT INTO tasks (id, task_list_id, position, title, notes, status, progress_percent, priority, estimate_minutes, due_at, completed_at, created_at, updated_at)
             VALUES
             (10, 1, 1, 'Task A', NULL, 'todo', 0, 3, NULL, NULL, NULL, 'now', 'now'),
             (11, 1, 2, 'Task B', NULL, 'todo', 0, 3, NULL, NULL, NULL, 'now', 'now'),
             (12, 2, 1, 'Task C', NULL, 'todo', 0, 3, NULL, NULL, NULL, 'now', 'now')",
            [],
        )
        .expect("seed tasks");

        let moved_position = move_task_to_position(&conn, 10, 2, Some(1)).expect("move task");
        assert_eq!(moved_position, 1);

        let positions = conn
            .prepare("SELECT id, task_list_id, position FROM tasks ORDER BY task_list_id ASC, position ASC, id ASC")
            .expect("prepare")
            .query_map([], |row| Ok((row.get::<_, i64>(0)?, row.get::<_, i64>(1)?, row.get::<_, i64>(2)?)))
            .expect("query")
            .collect::<Result<Vec<_>, _>>()
            .expect("collect");

        assert_eq!(positions, vec![(11, 1, 1), (10, 2, 1), (12, 2, 2)]);
    }
}
