import { filesize } from "filesize";
import { Duration } from "luxon";
import { Col, Row } from "react-bootstrap";
import type { Server } from "@/domain/server";
import { Task, TaskStatus } from "@/domain/task";
import i18n, { getUILanguage, type MessageKey } from "@/platform/i18n";
import ServerTaskManagement from "@/popup/components/server-task-management";
import type { Aria2Client } from "@/services/aria2-client";

interface Props {
  server: Server;
  aria2: Aria2Client;
  task: Task;
  onActionError: () => void;
}

const FILESIZE_BASE = { base: 2 } as const;

const STATUS_MESSAGES: Record<TaskStatus, MessageKey> = {
  [TaskStatus.Active]: "taskStatusActive",
  [TaskStatus.Complete]: "taskStatusComplete",
  [TaskStatus.Error]: "taskStatusError",
  [TaskStatus.Paused]: "taskStatusPaused",
  [TaskStatus.Removed]: "taskStatusRemoved",
  [TaskStatus.Waiting]: "taskStatusWaiting",
};

function formatETA(seconds: number): string {
  const milliseconds = seconds * 1000;
  const duration = Duration.fromMillis(milliseconds, {
    locale: getUILanguage(),
  });
  return duration.toISOTime()?.replace(/\.\d{3}$/, "") ?? "";
}

function ServerTask({ server, aria2, task, onActionError }: Props) {
  const filename = Task.filename(task);

  const progressPercent = task.totalLength > 0 ? Math.round((task.completedLength * 100) / task.totalLength) : 0;

  const getProgressVariant = () => {
    if (task.status === "error") {
      return "danger";
    } else if (task.status === "complete") {
      return "success";
    } else if (task.status === "paused") {
      return "warning";
    } else {
      return "primary";
    }
  };

  const status = i18n(STATUS_MESSAGES[task.status]);

  const eta = task.downloadSpeed !== 0 ? formatETA((task.totalLength - task.completedLength) / task.downloadSpeed) : "∞";

  const progressVariant = getProgressVariant();
  // Over the bar, the text needs a color that contrasts with it: white is too light on the yellow of a paused task.
  const progressTextClassOverBar = progressVariant === "warning" ? "text-black" : "text-white";
  const progressLabelClassName = "justify-content-center d-flex position-absolute top-0 w-100";

  return (
    <Row className="mt-2 gx-0 ps-2 pe-2 small">
      <Col xs={9}>
        <Row>
          {/* The whole name wraps rather than being cut off: a tooltip with the rest could not be read without a mouse. */}
          <Col xs={12} sm={12} className="align-self-start text-start text-break fw-bold">
            {filename}
          </Col>
          <Col xs={12} sm={12} className="align-self-start ps-4 text-start">
            {status}, {filesize(task.completedLength, FILESIZE_BASE)} / {filesize(task.totalLength, FILESIZE_BASE)}
            {Task.isActive(task) && `, ${eta}`}
          </Col>
          {Task.isActive(task) && (
            <Col xs={12} sm={12} className="align-self-start ps-4 text-start">
              {task.connections} {i18n("taskConnections")}, <i className="bi-arrow-down" aria-hidden="true" />
              <span className="visually-hidden">{i18n("statsDownloadSpeed")}</span> {filesize(task.downloadSpeed, FILESIZE_BASE)}/s -{" "}
              <i className="bi-arrow-up" aria-hidden="true" />
              <span className="visually-hidden">{i18n("statsUploadSpeed")}</span> {filesize(task.uploadSpeed, FILESIZE_BASE)}/s
            </Col>
          )}
        </Row>
      </Col>
      <Col xs={3} sm={3} className="align-self-start text-end">
        <ServerTaskManagement server={server} aria2={aria2} task={task} onError={onActionError} />
      </Col>
      <Col xs={12} sm={12}>
        <div className="progress position-relative">
          <div
            className={`progress-bar bg-${progressVariant}`}
            role="progressbar"
            style={{ width: `${progressPercent}%` }}
            aria-label={filename}
            aria-valuenow={progressPercent}
            aria-valuemin={0}
            aria-valuemax={100}
          />
          {/* The progress bar already gives the percentage to screen readers. */}
          {/* The label is drawn twice so each part of it contrasts with what is under it: the top copy is cut off where the bar ends. */}
          <small className={progressLabelClassName} style={{ clipPath: `inset(0 0 0 ${progressPercent}%)` }} data-testid="progress-label" aria-hidden="true">
            {progressPercent} %
          </small>
          <small
            className={`${progressLabelClassName} ${progressTextClassOverBar}`}
            style={{ clipPath: `inset(0 ${100 - progressPercent}% 0 0)` }}
            data-testid="progress-label-over-bar"
            aria-hidden="true"
          >
            {progressPercent} %
          </small>
        </div>
      </Col>
    </Row>
  );
}

export default ServerTask;
