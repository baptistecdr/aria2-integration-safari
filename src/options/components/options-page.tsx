import { useEffect, useRef, useState } from "react";
import { Alert, Button, Nav, Tab } from "react-bootstrap";
import { ExtensionOptions } from "@/domain/extension-options";
import { Server } from "@/domain/server";
import ExtensionOptionsTab from "@/options/components/extension-options-tab";
import ServerOptionsTab from "@/options/components/server-options-tab";
import i18n from "@/platform/i18n";
import { AlertProps } from "@/shared/ui/alert-props";
import { useExtensionOptions } from "@/shared/ui/extension-options-provider";

const TABS_ID = "options-tabs";
const EXTENSION_OPTIONS_TAB = "extension-options";

export default function OptionsPage() {
  const [activeTab, setActiveTab] = useState(EXTENSION_OPTIONS_TAB);
  const focusActiveTab = useRef(false);
  const [alertProps, setAlertProps] = useState(AlertProps.none());
  const { extensionOptions, updateExtensionOptions } = useExtensionOptions();

  // The deleted server's Delete button is gone, so focus would fall back to the page: move it to the tab now shown.
  useEffect(() => {
    if (focusActiveTab.current) {
      focusActiveTab.current = false;
      document.getElementById(`${TABS_ID}-tab-${activeTab}`)?.focus();
    }
  }, [activeTab]);

  const addServer = async () => {
    const server = Server.create();
    try {
      await updateExtensionOptions((options) => ExtensionOptions.withServer(options, server));
    } catch (error) {
      console.error(error);
      setAlertProps(AlertProps.error(i18n("serverOptionsAddError")));
      return;
    }
    setAlertProps(AlertProps.none());
    setActiveTab(server.uuid);
  };

  const deleteServer = async (server: Server) => {
    const newExtensionOptions = await updateExtensionOptions((options) => ExtensionOptions.withoutServer(options, server));
    const serverKeys = Object.keys(newExtensionOptions.servers);
    const newActiveTab = serverKeys.length === 0 ? EXTENSION_OPTIONS_TAB : serverKeys[0];
    focusActiveTab.current = true;
    setActiveTab(newActiveTab);
  };

  const servers = Object.entries(extensionOptions.servers);

  // Adding a server is an action, not a page: it is a button beside the tabs rather than a tab of its own.
  return (
    <Tab.Container id={TABS_ID} activeKey={activeTab} onSelect={(selectedTab) => setActiveTab(selectedTab ?? EXTENSION_OPTIONS_TAB)}>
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
      {alertProps.show && (
        <Alert variant={alertProps.variant} className="mt-3 mb-0" onClose={() => setAlertProps(AlertProps.none())} closeLabel={i18n("alertClose")} dismissible>
          {alertProps.message}
        </Alert>
      )}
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
