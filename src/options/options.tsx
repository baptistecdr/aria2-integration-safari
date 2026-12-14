import "bootstrap/dist/css/bootstrap.css";
import "bootstrap";
import "bootstrap-icons/font/bootstrap-icons.css";
import React from "react";
import { Container } from "react-bootstrap";
import { createRoot } from "react-dom/client";
import OptionsPage from "@/options/components/options-page";
import i18n from "@/platform/i18n";
import { ExtensionOptionsProvider } from "@/shared/ui/extension-options-provider";
import { localizeDocument } from "@/shared/ui/localize-document";

const PAGE_TITLE = `${i18n("extName")} – ${i18n("extensionOptionsTitle")}`;

localizeDocument(PAGE_TITLE);

const container = document.getElementById("root");
const root = createRoot(container!);

root.render(
  <React.StrictMode>
    <Container as="main" className="p-3" fluid>
      <h1 className="visually-hidden">{PAGE_TITLE}</h1>
      <ExtensionOptionsProvider>
        <OptionsPage />
      </ExtensionOptionsProvider>
    </Container>
  </React.StrictMode>,
);
