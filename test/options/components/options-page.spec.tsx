import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { useState } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ExtensionOptions } from "@/domain/extension-options";
import { Server } from "@/domain/server";
import OptionsPage from "@/options/components/options-page";
import { useExtensionOptions } from "@/shared/ui/extension-options-provider";

vi.mock("@/platform/i18n", () => ({
  default: (key: string) => key,
}));

vi.mock("@/shared/ui/extension-options-provider", () => ({
  useExtensionOptions: vi.fn(),
}));

function withServers(...servers: Server[]) {
  return servers.reduce((options, server) => ExtensionOptions.withServer(options, server), ExtensionOptions.create());
}

function useStoredOptions(initial: ExtensionOptions) {
  const [extensionOptions, setExtensionOptions] = useState(initial);
  const updateExtensionOptions = async (updater: (options: ExtensionOptions) => ExtensionOptions) => {
    const next = updater(extensionOptions);
    setExtensionOptions(next);
    return next;
  };
  return { extensionOptions, updateExtensionOptions };
}

async function deleteServerFromItsTab(name: string) {
  const tab = screen.getByRole("tab", { name });
  await userEvent.click(tab);
  const pane = document.getElementById(tab.getAttribute("aria-controls") ?? "") as HTMLElement;
  await userEvent.click(within(pane).getByRole("button", { name: "serverOptionsDelete" }));
  const dialog = await screen.findByRole("dialog");
  await userEvent.click(within(dialog).getByRole("button", { name: "serverOptionsDelete" }));
}

describe("OptionsPage", () => {
  const first = Server.create({ uuid: "first", name: "First" });
  const second = Server.create({ uuid: "second", name: "Second" });

  beforeEach(() => {
    vi.clearAllMocks();
  });

  it("shows an error when a server can't be added", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    vi.mocked(useExtensionOptions).mockReturnValue({
      extensionOptions: withServers(first),
      updateExtensionOptions: vi.fn().mockRejectedValue(new Error("Storage failed")),
    } as ReturnType<typeof useExtensionOptions>);
    render(<OptionsPage />);

    await userEvent.click(screen.getByRole("button", { name: "serverOptionsAddServer" }));

    expect(await screen.findByRole("alert")).toHaveTextContent("serverOptionsAddError");
    expect(screen.getAllByRole("tab")).toHaveLength(2);
  });

  it("moves focus to the remaining server's tab after a server is deleted", async () => {
    const initial = withServers(first, second);
    vi.mocked(useExtensionOptions).mockImplementation(() => useStoredOptions(initial) as ReturnType<typeof useExtensionOptions>);
    render(<OptionsPage />);

    await deleteServerFromItsTab("Second");

    await waitFor(() => expect(screen.queryByRole("tab", { name: "Second" })).not.toBeInTheDocument());
    await waitFor(() => expect(screen.getByRole("tab", { name: "First" })).toHaveFocus());
  });

  it("moves focus to the options tab after the last server is deleted", async () => {
    const initial = withServers(first);
    vi.mocked(useExtensionOptions).mockImplementation(() => useStoredOptions(initial) as ReturnType<typeof useExtensionOptions>);
    render(<OptionsPage />);

    await deleteServerFromItsTab("First");

    await waitFor(() => expect(screen.getByRole("tab", { name: "extensionOptionsTitle" })).toHaveFocus());
  });
});
