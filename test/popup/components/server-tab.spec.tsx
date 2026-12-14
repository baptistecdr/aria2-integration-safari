import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { Server } from "@/domain/server";
import ServerTab from "@/popup/components/server-tab";
import { POLL_INTERVAL_MS } from "@/popup/hooks/use-aria2-tasks";
import { type Aria2Client, createAria2Client } from "@/services/aria2-client";

vi.mock("@/shared/ui/extension-options-provider", () => ({
  useExtensionOptions: vi.fn(),
}));

vi.mock("@/services/aria2-client", () => ({
  createAria2Client: vi.fn(),
}));

const globalStat = { downloadSpeed: 1048576, uploadSpeed: 1048576, numActive: 0, numWaiting: 0, numStopped: 0, numStoppedTotal: 0 };

function fakeClient(overrides: Partial<Aria2Client> = {}) {
  return {
    getGlobalStat: vi.fn().mockResolvedValue(globalStat),
    getTasks: vi.fn().mockResolvedValue([]),
    purgeDownloadResult: vi.fn().mockResolvedValue("OK"),
    ...overrides,
  } as unknown as Aria2Client;
}
vi.mock("filesize", () => ({
  filesize: vi.fn(() => "1 MB"),
}));
vi.mock("@/popup/components/server-add-tasks", () => ({
  default: () => <div>ServerAddTasks</div>,
}));
vi.mock("@/popup/components/server-task", () => ({
  default: ({ task }: any) => <div>ServerTask {task.gid}</div>,
}));

const server = { name: "Server1" };

describe("ServerTab", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.mocked(createAria2Client).mockReturnValue(fakeClient());
  });

  it("shows stats and buttons after loading", async () => {
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());

    expect(screen.getByText(/1 MB\/s/)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /Translated: serverAdd/ })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /Translated: serverPurge/ })).toBeInTheDocument();
  });

  it("shows ServerAddTasks when Add button is clicked", async () => {
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());

    fireEvent.click(screen.getByRole("button", { name: /Translated: serverAdd/ }));

    expect(screen.getByText("ServerAddTasks")).toBeInTheDocument();
  });

  it("purges the finished downloads when Purge button is clicked", async () => {
    const client = fakeClient();
    vi.mocked(createAria2Client).mockReturnValue(client);
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());
    fireEvent.click(screen.getByRole("button", { name: /Translated: serverPurge/ }));
    expect(client.purgeDownloadResult).toHaveBeenCalled();
  });

  it("announces a purge the server could not complete", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.mocked(createAria2Client).mockReturnValue(fakeClient({ purgeDownloadResult: vi.fn().mockRejectedValue(new Error("Connection failed")) }));
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());

    fireEvent.click(screen.getByRole("button", { name: "Translated: serverPurge" }));

    expect(await screen.findByRole("alert")).toHaveTextContent("Translated: serverActionError");
  });

  it("announces the same error again when another action fails", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.mocked(createAria2Client).mockReturnValue(fakeClient({ purgeDownloadResult: vi.fn().mockRejectedValue(new Error("Connection failed")) }));
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());
    const purgeButton = screen.getByRole("button", { name: "Translated: serverPurge" });

    fireEvent.click(purgeButton);
    const firstAlert = await screen.findByRole("alert");
    fireEvent.click(purgeButton);

    // A new alert element is what makes screen readers announce it: the same element with the same text stays silent.
    await waitFor(() => expect(screen.getByRole("alert")).not.toBe(firstAlert));
    expect(screen.getByRole("alert")).toHaveTextContent("Translated: serverActionError");
  });

  it("tells whether the add form is open", async () => {
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());
    const addButton = screen.getByRole("button", { name: "Translated: serverAdd" });
    expect(addButton).toHaveAttribute("aria-expanded", "false");

    fireEvent.click(addButton);

    expect(addButton).toHaveAttribute("aria-expanded", "true");
  });

  it("names the speeds for screen readers", async () => {
    render(<ServerTab server={server as any} />);
    await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());

    expect(screen.getByText("Translated: statsDownloadSpeed")).toHaveClass("visually-hidden");
    expect(screen.getByText("Translated: statsUploadSpeed")).toHaveClass("visually-hidden");
  });

  it("shows the tasks of the server", async () => {
    vi.mocked(createAria2Client).mockReturnValue(fakeClient({ getTasks: vi.fn().mockResolvedValue([{ gid: "gid-1" }, { gid: "gid-2" }]) }));

    render(<ServerTab server={server as any} />);

    await waitFor(() => expect(screen.getByText("ServerTask gid-1")).toBeInTheDocument());
    expect(screen.getByText("ServerTask gid-2")).toBeInTheDocument();
  });

  it("shows error message when server call fails", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.mocked(createAria2Client).mockReturnValue(fakeClient({ getGlobalStat: vi.fn().mockRejectedValue(new Error("Connection failed")) }));

    render(<ServerTab server={server as any} />);

    await waitFor(() => expect(screen.getByRole("alert")).toHaveTextContent("Translated: serverError"));

    expect(screen.queryByText(/Translated: serverNoTasks/)).not.toBeInTheDocument();
  });

  describe("when the server stops answering after the tasks were shown", () => {
    afterEach(() => {
      vi.useRealTimers();
    });

    it("shows only the error until the server answers again", async () => {
      vi.useFakeTimers({ shouldAdvanceTime: true });
      vi.spyOn(console, "error").mockImplementation(() => {});
      const getGlobalStat = vi.fn().mockResolvedValueOnce(globalStat).mockRejectedValueOnce(new Error("Connection failed")).mockResolvedValue(globalStat);
      vi.mocked(createAria2Client).mockReturnValue(fakeClient({ getGlobalStat, getTasks: vi.fn().mockResolvedValue([{ gid: "gid-1" }]) }));

      render(<ServerTab server={server as any} />);
      await waitFor(() => expect(screen.getByText("ServerTask gid-1")).toBeInTheDocument());

      await vi.advanceTimersByTimeAsync(POLL_INTERVAL_MS);
      await waitFor(() => expect(screen.getByRole("alert")).toHaveTextContent("Translated: serverError"));
      expect(screen.queryByText("ServerTask gid-1")).not.toBeInTheDocument();

      await vi.advanceTimersByTimeAsync(POLL_INTERVAL_MS);
      await waitFor(() => expect(screen.getByText("ServerTask gid-1")).toBeInTheDocument());
      expect(screen.queryByRole("alert")).not.toBeInTheDocument();
    });
  });

  describe("when the server is changed elsewhere while the popup is open", () => {
    const savedServer = Server.create({ uuid: "server-1", name: "Server1", host: "aria2.lan", port: 6800 });

    it("connects to the server with its new settings", async () => {
      const oldClient = fakeClient();
      const newClient = fakeClient();
      vi.mocked(createAria2Client).mockReturnValueOnce(oldClient).mockReturnValueOnce(newClient);
      const { rerender } = render(<ServerTab server={savedServer} />);
      await waitFor(() => expect(oldClient.getGlobalStat).toHaveBeenCalled());

      rerender(<ServerTab server={{ ...savedServer, port: 6801 }} />);

      await waitFor(() => expect(newClient.getGlobalStat).toHaveBeenCalled());
      expect(createAria2Client).toHaveBeenLastCalledWith(expect.objectContaining({ host: "aria2.lan", port: 6801 }));
    });

    it("keeps its connection when only settings it does not use change", async () => {
      const { rerender } = render(<ServerTab server={savedServer} />);
      await waitFor(() => expect(screen.getByText(/Translated: serverNoTasks/)).toBeInTheDocument());

      rerender(<ServerTab server={{ ...savedServer, name: "Renamed", rpcParameters: { split: "5" } }} />);

      expect(createAria2Client).toHaveBeenCalledTimes(1);
    });
  });
});
