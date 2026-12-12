import "bootstrap/dist/css/bootstrap.css";
import "bootstrap";
import "bootstrap-icons/font/bootstrap-icons.css";
import React, { useState } from "react";
import { Button, Container, Nav, Tab } from "react-bootstrap";
import { createRoot } from "react-dom/client";
import { ExtensionOptions } from "@/domain/extension-options";
import { Server } from "@/domain/server";
import ExtensionOptionsTab from "@/options/components/extension-options-tab";
import ServerOptionsTab from "@/options/components/server-options-tab";
import i18n from "@/platform/i18n";
import { ExtensionOptionsProvider, useExtensionOptions } from "@/shared/ui/extension-options-provider";
import { localizeDocument } from "@/shared/ui/localize-document";

const EXTENSION_OPTIONS_TAB = "extension-options";

const PAGE_TITLE = `${i18n("extName")} – ${i18n("extensionOptionsTitle")}`;

function Options() {
  const [activeTab, setActiveTab] = useState(EXTENSION_OPTIONS_TAB);
  const { extensionOptions, updateExtensionOptions } = useExtensionOptions();

  const addServer = async () => {
    const server = Server.create();
    await updateExtensionOptions((options) => ExtensionOptions.withServer(options, server));
    setActiveTab(server.uuid);
  };

  const deleteServer = async (server: Server) => {
    const newExtensionOptions = await updateExtensionOptions((options) => ExtensionOptions.withoutServer(options, server));
    const serverKeys = Object.keys(newExtensionOptions.servers);
    const newActiveTab = serverKeys.length === 0 ? EXTENSION_OPTIONS_TAB : serverKeys[0];
    setActiveTab(newActiveTab);
  };

  const servers = Object.entries(extensionOptions.servers);

  // Adding a server is an action, not a page: it is a button beside the tabs rather than a tab of its own.
  return (
    <Tab.Container id="options-tabs" activeKey={activeTab} onSelect={(selectedTab) => setActiveTab(selectedTab ?? EXTENSION_OPTIONS_TAB)}>
      <div className="d-flex flex-wrap align-items-end border-bottom">
        <Nav variant="tabs" className="border-bottom-0">
          {servers.map(([id, server]) => (
            <Nav.Item key={`tab-${id}`}>
              <Nav.Link eventKey={id}>{server.name}</Nav.Link>
            </Nav.Item>
          ))}
          <Nav.Item>
            <Nav.Link eventKey={EXTENSION_OPTIONS_TAB}>{i18n("extensionOptionsTitle")}</Nav.Link>
          </Nav.Item>
        </Nav>
        <Button variant="link" className="text-decoration-none" onClick={addServer}>
          <i className="bi bi-plus-lg" aria-hidden="true" /> {i18n("serverOptionsAddServer")}
        </Button>
      </div>
      <Tab.Content>
        {servers.map(([id, server]) => (
          <Tab.Pane key={`pane-${id}`} eventKey={id}>
            <ServerOptionsTab key={`server-${id}`} server={server} deleteServer={deleteServer} />
          </Tab.Pane>
        ))}
        <Tab.Pane eventKey={EXTENSION_OPTIONS_TAB}>
          <ExtensionOptionsTab />
        </Tab.Pane>
      </Tab.Content>
    </Tab.Container>
  );
}

localizeDocument(PAGE_TITLE);

const container = document.getElementById("root");
const root = createRoot(container!);

root.render(
  <React.StrictMode>
    <Container as="main" className="p-3" fluid>
      <h1 className="visually-hidden">{PAGE_TITLE}</h1>
      <ExtensionOptionsProvider>
        <Options />
      </ExtensionOptionsProvider>
    </Container>
  </React.StrictMode>,
);
