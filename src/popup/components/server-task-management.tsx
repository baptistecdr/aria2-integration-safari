import { Button } from "react-bootstrap";
import type { Server } from "@/domain/server";
import { Task } from "@/domain/task";
import i18n from "@/platform/i18n";
import type { Aria2Client } from "@/services/aria2-client";
import { captureUrl } from "@/services/capture";
import { runLoggingErrors } from "@/services/run-logging-errors";
import { useCurrentTab } from "@/shared/ui/current-tab-provider";

interface Props {
  server: Server;
  aria2: Aria2Client;
  task: Task;
  onError: () => void;
}

// What the first button does now: pause an active download, resume a paused one, retry a failed one.
function playPauseRetryLabel(task: Task, filename: string): string {
  if (Task.isActive(task)) {
    return i18n("taskPause", filename);
  }
  if (Task.isPaused(task)) {
    return i18n("taskResume", filename);
  }
  return i18n("taskRetry", filename);
}

function ServerTaskManagement({ server, aria2, task, onError }: Props) {
  const currentTab = useCurrentTab();
  const filename = Task.filename(task);

  const playPauseOrRetry = () => {
    if (Task.isActive(task)) {
      return aria2.pause(task.gid);
    }
    if (Task.isPaused(task)) {
      return aria2.unpause(task.gid);
    }
    // Failed: download it again.
    return captureUrl(aria2, server, {
      url: task.files[0].uris[0].uri,
      incognito: !!currentTab?.incognito,
      directory: task.dir,
      filename,
    });
  };

  const reportingErrors = async (action: () => Promise<unknown>) => {
    if (!(await runLoggingErrors(action))) {
      onError();
    }
  };

  const onClickPlayPauseRetry = () => reportingErrors(playPauseOrRetry);

  const onClickDelete = () => reportingErrors(() => (Task.isStopped(task) ? aria2.removeDownloadResult(task.gid) : aria2.remove(task.gid)));

  // The labels name the file: the popup lists several downloads, each with the same buttons.
  const deleteLabel = i18n("taskDelete", filename);

  if (Task.isActive(task) || Task.isPaused(task) || Task.isError(task)) {
    return (
      <>
        <Button variant="primary" size="sm" className="btn-left" aria-label={playPauseRetryLabel(task, filename)} onClick={onClickPlayPauseRetry}>
          {Task.isActive(task) && <i className="bi bi-pause" aria-hidden="true" />}
          {Task.isPaused(task) && <i className="bi bi-play" aria-hidden="true" />}
          {Task.isError(task) && <i className="bi bi-arrow-repeat" aria-hidden="true" />}
        </Button>
        <Button variant="danger" size="sm" className="btn-right" aria-label={deleteLabel} onClick={onClickDelete}>
          <i className="bi bi-trash" aria-hidden="true" />
        </Button>
      </>
    );
  }
  return (
    <Button variant="danger" size="sm" aria-label={deleteLabel} onClick={onClickDelete}>
      <i className="bi bi-trash" aria-hidden="true" />
    </Button>
  );
}

export default ServerTaskManagement;
