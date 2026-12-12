import { type SubmitEvent, useEffect, useRef, useState } from "react";
import { Button, Col, Form, InputGroup, Row } from "react-bootstrap";
import type { Server } from "@/domain/server";
import i18n from "@/platform/i18n";
import type { Aria2Client } from "@/services/aria2-client";
import { captureTorrentFile, captureUrl } from "@/services/capture";
import { runLoggingErrors } from "@/services/run-logging-errors";
import { AlertProps } from "@/shared/ui/alert-props";
import { useCurrentTab } from "@/shared/ui/current-tab-provider";

interface Props {
  aria2: Aria2Client;
  server: Server;
  // Tells whether the downloads were sent, so that the outcome is shown and announced.
  onNotice: (notice: AlertProps) => void;
}

const DEFAULT_FORM_FILES = { files: null } as HTMLInputElement;

function ServerAddTasks({ aria2, server, onNotice }: Props) {
  const [formUrls, setFormUrls] = useState<string[]>([]);
  const [formFiles, setFormFiles] = useState(DEFAULT_FORM_FILES);
  const currentTab = useCurrentTab();
  const urlsRef = useRef<HTMLTextAreaElement>(null);

  // The form opens from the Add button: focus moves into it, where the user goes next.
  useEffect(() => {
    urlsRef.current?.focus();
  }, []);

  const incognito = !!currentTab?.incognito;

  const formAddUrlsOnSubmit = (formEvent: SubmitEvent<HTMLFormElement>) => {
    formEvent.preventDefault();
    const urls = formUrls.filter((url) => url.trim() !== "");
    if (urls.length === 0) {
      return;
    }
    // The form is cleared right away: the outcome is shown once every download has been sent.
    void Promise.all(urls.map((url) => runLoggingErrors(() => captureUrl(aria2, server, { url, incognito })))).then((results) =>
      onNotice(results.every(Boolean) ? AlertProps.success(i18n("addUrlSuccess", server.name)) : AlertProps.error(i18n("addUrlError", server.name))),
    );
    formEvent.currentTarget.reset();
    setFormUrls([]);
  };

  const formAddFilesOnSubmit = (formEvent: SubmitEvent<HTMLFormElement>) => {
    formEvent.preventDefault();
    if (formFiles.files !== null && formFiles.files.length > 0) {
      void Promise.all(Array.from(formFiles.files, (file) => runLoggingErrors(() => captureTorrentFile(aria2, server, file, incognito)))).then((results) =>
        onNotice(results.every(Boolean) ? AlertProps.success(i18n("addFileSuccess", server.name)) : AlertProps.error(i18n("addFileError", server.name))),
      );
      formEvent.currentTarget.reset();
      setFormFiles(DEFAULT_FORM_FILES);
    }
  };

  return (
    <Row className="mt-2 gx-0 ps-2 pe-2">
      <Col xs={12} sm={12} className="mb-3">
        <Form onSubmit={formAddUrlsOnSubmit}>
          <Form.Group controlId="form-add-urls">
            <Form.Label>{i18n("addTaskAddUrls")}</Form.Label>
            <InputGroup>
              <Form.Control
                ref={urlsRef}
                as="textarea"
                rows={5}
                placeholder={i18n("addTaskAddUrlsPlaceholder")}
                value={formUrls.join("\n")}
                onChange={(e) => setFormUrls(e.target.value.split("\n"))}
              />
              <Button type="submit" variant="primary" size="sm">
                {i18n("addTaskAdd")}
              </Button>
            </InputGroup>
          </Form.Group>
        </Form>
      </Col>
      <Col xs={12} sm={12} className="mb-3">
        <Form onSubmit={formAddFilesOnSubmit}>
          <Form.Group controlId="form-add-files">
            <Form.Label>{i18n("addTaskAddFiles")}</Form.Label>
            <InputGroup>
              <Form.Control
                type="file"
                size="sm"
                accept="application/x-bittorrent, .torrent, application/metalink4+xml, application/metalink+xml, .meta4, .metalink"
                onChange={(e) => setFormFiles(e.target as HTMLInputElement)}
                multiple
              />
              <Button type="submit" variant="primary" size="sm">
                {i18n("addTaskAdd")}
              </Button>
            </InputGroup>
          </Form.Group>
        </Form>
      </Col>
    </Row>
  );
}

export default ServerAddTasks;
