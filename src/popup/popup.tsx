import React from "react";
import { createRoot } from "react-dom/client";
import "bootstrap-icons/font/bootstrap-icons.css";
import "bootstrap/dist/css/bootstrap.css";
import "bootstrap";
import { Container } from "react-bootstrap";
import i18n from "@/platform/i18n";
import { CurrentTabProvider } from "@/shared/ui/current-tab-provider";
import { ExtensionOptionsProvider } from "@/shared/ui/extension-options-provider";
import { localizeDocument } from "@/shared/ui/localize-document";
import ServersTabs from "./components/servers-tabs";

localizeDocument(i18n("extName"));

const container = document.getElementById("root");
const root = createRoot(container!);

root.render(
  <React.StrictMode>
    <Container
      as="main"
      // Size from the space Safari gives the popup, not from the device: a sheet (iPhone, folded iPhone Duo) fills its
      // width, and a popover (Mac, iPad, unfolded iPhone Duo), which shrinks to its content, keeps at least 576px.
      // The minimum is capped to the screen because a popover's own viewport cannot tell how much room there is.
      style={{
        width: "100%",
        minWidth: `${Math.min(576, window.screen.width)}px`,
      }}
      className="p-3"
      fluid
    >
      <h1 className="visually-hidden">{i18n("extName")}</h1>
      <ExtensionOptionsProvider>
        <CurrentTabProvider>
          <ServersTabs />
        </CurrentTabProvider>
      </ExtensionOptionsProvider>
    </Container>
  </React.StrictMode>,
);
