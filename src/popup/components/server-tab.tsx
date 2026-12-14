import { filesize } from "filesize";
import { useCallback, useId, useMemo, useState } from "react";
import { Alert, Button, Col, Container, Row } from "react-bootstrap";
import type { Server } from "@/domain/server";
import i18n from "@/platform/i18n";
import ServerAddTasks from "@/popup/components/server-add-tasks";
import ServerTask from "@/popup/components/server-task";
import "bootstrap/dist/css/bootstrap.css";
import "bootstrap/dist/js/bootstrap";
import "./server-tab.css";
import { LoadingSpinner } from "@/popup/components/loading-spinner";
import { useAria2Tasks } from "@/popup/hooks/use-aria2-tasks";
import { createAria2Client } from "@/services/aria2-client";
import { runLoggingErrors } from "@/services/run-logging-errors";
import { AlertProps } from "@/shared/ui/alert-props";

const FILESIZE_BASE = { base: 2 } as const;

interface Props {
  server: Server;
}

function ServerTab({ server }: Props) {
  // The server can be changed elsewhere while the popup is open: reconnect when a setting of the connection changes, but
  // not on a rename or new download parameters.
  const { secure, host, port, path, secret } = server;
  const aria2 = useMemo(() => createAria2Client({ secure, host, port, path, secret }), [secure, host, port, path, secret]);
  const { loading, failed, globalStat, tasks } = useAria2Tasks(aria2);
  const [showAddTask, setShowAddTask] = useState(false);
  // The outcome of the last action, announced to screen readers: the errors would otherwise only be logged. Each notice
  // gets a new key, so that its alert is added again and announced, even when it says the same as the one shown.
  const [notice, setNoticeState] = useState({ ...AlertProps.none(), key: 0 });
  const setNotice = useCallback((next: AlertProps) => setNoticeState((previous) => ({ ...next, key: previous.key + 1 })), []);
  const addTasksId = useId();

  const onActionError = useCallback(() => setNotice(AlertProps.error(i18n("serverActionError"))), [setNotice]);

  // Purging only clears finished downloads from aria2's list, which it forgets on restart anyway: no confirmation.
  const onClickPurge = async () => {
    if (!(await runLoggingErrors(() => aria2.purgeDownloadResult()))) {
      onActionError();
    }
  };

  const toggleAddTask = useCallback(() => {
    setShowAddTask((prev) => !prev);
  }, []);

  if (loading) {
    return <LoadingSpinner />;
  }

  const showTaskList = !showAddTask;

  return (
    <Container fluid>
      <Row>
        <Col xs={6} className="align-self-baseline text-start stats">
          <i className="bi-arrow-down" aria-hidden="true" />
          <span className="visually-hidden">{i18n("statsDownloadSpeed")}</span> {filesize(globalStat.downloadSpeed, FILESIZE_BASE)}/s -{" "}
          <i className="bi-arrow-up" aria-hidden="true" />
          <span className="visually-hidden">{i18n("statsUploadSpeed")}</span> {filesize(globalStat.uploadSpeed, FILESIZE_BASE)}/s
        </Col>
        <Col xs={6} className="align-self-baseline text-end">
          <Button variant="primary" size="sm" className="btn-left" onClick={toggleAddTask} aria-expanded={showAddTask} aria-controls={addTasksId}>
            {showAddTask ? i18n("serverCancel") : i18n("serverAdd")}
          </Button>
          <Button variant="danger" size="sm" className="btn-right" onClick={onClickPurge}>
            {i18n("serverPurge")}
          </Button>
        </Col>
        <Col xs={12}>
          <hr className="mt-2 mb-2" />
        </Col>
      </Row>
      {notice.show && (
        <Row>
          <Col xs={12}>
            <Alert
              key={notice.key}
              variant={notice.variant}
              className="py-2 small alert-compact"
              onClose={() => setNotice(AlertProps.none())}
              closeLabel={i18n("alertClose")}
              dismissible
            >
              {notice.message}
            </Alert>
          </Col>
        </Row>
      )}
      <div id={addTasksId}>{showAddTask && <ServerAddTasks aria2={aria2} server={server} onNotice={setNotice} />}</div>
      {/* When the last refresh failed, only the error is shown: the tasks of an earlier refresh may be out of date and
          their actions would fail. */}
      {showTaskList && failed && (
        <Row>
          <Col xs={12}>
            <em role="alert">{i18n("serverError")}</em>
          </Col>
        </Row>
      )}
      {showTaskList && !failed && tasks.length === 0 && (
        <Row>
          <Col xs={12}>
            <em>{i18n("serverNoTasks")}</em>
          </Col>
        </Row>
      )}
      {showTaskList && !failed && tasks.map((task) => <ServerTask key={task.gid} server={server} aria2={aria2} task={task} onActionError={onActionError} />)}
    </Container>
  );
}

export default ServerTab;
