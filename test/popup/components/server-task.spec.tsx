import { render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import type { Server } from "@/domain/server";
import { type Task, TaskStatus } from "@/domain/task";
import ServerTask from "@/popup/components/server-task";
import type { Aria2Client } from "@/services/aria2-client";

vi.mock("@/popup/components/server-task-management", () => ({
  default: () => <div data-testid="task-management">Task Management</div>,
}));

// A fake aria2 client: every method resolves.
const aria2 = {
  addUri: vi.fn(),
  addTorrent: vi.fn(),
  addMetalink: vi.fn(),
  pause: vi.fn().mockResolvedValue("OK"),
  unpause: vi.fn().mockResolvedValue("OK"),
  remove: vi.fn().mockResolvedValue("OK"),
  removeDownloadResult: vi.fn().mockResolvedValue("OK"),
  purgeDownloadResult: vi.fn().mockResolvedValue("OK"),
  getGlobalStat: vi.fn(),
  getTasks: vi.fn(),
} satisfies Aria2Client;

describe("ServerTask", () => {
  const server: Server = {
    uuid: "test-uuid",
    name: "Test Server",
    rpcParameters: {},
  } as Server;
  let task: Task;

  beforeEach(() => {
    task = {
      gid: "123",
      status: TaskStatus.Active,
      completedLength: 50000000,
      totalLength: 100000000,
      downloadSpeed: 1000000,
      uploadSpeed: 10000,
      connections: 1337,
      uploadLength: 0,
      dir: "/downloads",
      files: [{ completedLength: 50000000, length: 100000000, path: "/downloads/test-file.mp4", uris: [] }],
    } as Task;
  });

  it("renders active task correctly", () => {
    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText("test-file.mp4")).toBeInTheDocument();

    expect(screen.getByText(/taskStatusActive/)).toBeInTheDocument();
    expect(screen.getByText(/47.68 MiB/)).toBeInTheDocument(); // Completed size
    expect(screen.getByText(/95.37 MiB/)).toBeInTheDocument(); // Total size

    expect(screen.getByText(/1337/)).toBeInTheDocument(); // Connections
    expect(screen.getByText(/taskConnections/)).toBeInTheDocument();
    expect(screen.getByText(/976.56 KiB\/s/)).toBeInTheDocument(); // Download speed
    expect(screen.getByText(/9.77 KiB\/s/)).toBeInTheDocument(); // Upload speed

    expect(screen.getByTestId("progress-label")).toHaveTextContent("50 %"); // Progress percentage

    expect(screen.getByTestId("task-management")).toBeInTheDocument();
  });

  it("renders completed task correctly", () => {
    task.status = TaskStatus.Complete;
    task.completedLength = task.totalLength;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText(/taskStatusComplete/)).toBeInTheDocument();
    expect(screen.queryByText(/∞/)).not.toBeInTheDocument(); // ETA isn't shown for completed tasks

    const progressBar = document.querySelector(".bg-success");
    expect(progressBar).toBeInTheDocument();
    expect(screen.getByTestId("progress-label")).toHaveTextContent("100 %");
  });

  it("renders paused task correctly", () => {
    task.status = TaskStatus.Paused;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText(/taskStatusPaused/)).toBeInTheDocument();
    expect(screen.queryByText(/connections/i)).not.toBeInTheDocument(); // No connections shown for paused

    const progressBar = document.querySelector(".bg-warning");
    expect(progressBar).toBeInTheDocument();
  });

  it("renders error task correctly", () => {
    task.status = TaskStatus.Error;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText(/taskStatusError/)).toBeInTheDocument();

    const progressBar = document.querySelector(".bg-danger");
    expect(progressBar).toBeInTheDocument();
  });

  it("shows infinite ETA when download speed is zero", () => {
    task.downloadSpeed = 0;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText(/∞/)).toBeInTheDocument();
  });

  it("formats ETA correctly", () => {
    // Set speed so that ETA is exactly 50 seconds
    task.downloadSpeed = (task.totalLength - task.completedLength) / 50;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText(/00:00:50/)).toBeInTheDocument();
  });

  it("gives the progress bar the file name and percentage", () => {
    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    const progressBar = screen.getByRole("progressbar", { name: "test-file.mp4" });
    expect(progressBar).toHaveAttribute("aria-valuenow", "50");
    expect(progressBar).toHaveAttribute("aria-valuemax", "100");
  });

  it.each([
    [TaskStatus.Paused, "text-black"],
    [TaskStatus.Active, "text-white"],
  ])("writes the percentage of a %s task with %s over the bar", (status, colorClass) => {
    task.status = status;
    task.completedLength = task.totalLength * 0.8;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByTestId("progress-label-over-bar")).toHaveClass(colorClass);
  });

  it.each([
    [0, "inset(0px 100% 0px 0px)"],
    [50, "inset(0px 50% 0px 0px)"],
    [100, "inset(0px 0% 0px 0px)"],
  ])("cuts each copy of the percentage off where the bar ends at %i %", (percent, clipPath) => {
    task.completedLength = (task.totalLength * percent) / 100;

    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByTestId("progress-label-over-bar").style.clipPath).toBe(clipPath);
    expect(screen.getByTestId("progress-label").style.clipPath).toBe(`inset(0px 0px 0px ${percent}%)`);
  });

  it("names the speeds for screen readers", () => {
    render(<ServerTask server={server} aria2={aria2} task={task} onActionError={vi.fn()} />);

    expect(screen.getByText(/statsDownloadSpeed/)).toHaveClass("visually-hidden");
    expect(screen.getByText(/statsUploadSpeed/)).toHaveClass("visually-hidden");
  });
});
