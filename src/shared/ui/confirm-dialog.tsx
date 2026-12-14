import { useId, useRef } from "react";
import { Button, Modal } from "react-bootstrap";
import i18n from "@/platform/i18n";

interface Props {
  show: boolean;
  question: string;
  // What the action will do, under the question.
  detail?: string;
  confirmLabel: string;
  cancelLabel: string;
  onConfirm: () => void;
  onCancel: () => void;
}

// Asks to confirm an action that can't be undone. The modal keeps focus inside it, closes on Escape and gives focus back
// to the button that opened it. Focus starts on Cancel, the safe choice.
export function ConfirmDialog({ show, question, detail, confirmLabel, cancelLabel, onConfirm, onCancel }: Props) {
  const titleId = useId();
  const detailId = useId();
  const cancelRef = useRef<HTMLButtonElement>(null);

  return (
    <Modal
      show={show}
      onHide={onCancel}
      onEntered={() => cancelRef.current?.focus()}
      aria-labelledby={titleId}
      aria-describedby={detail ? detailId : undefined}
      centered
    >
      <Modal.Header closeButton closeLabel={i18n("alertClose")}>
        <Modal.Title id={titleId} as="h2" className="fs-5">
          {question}
        </Modal.Title>
      </Modal.Header>
      {detail && (
        <Modal.Body>
          <p id={detailId} className="mb-0">
            {detail}
          </p>
        </Modal.Body>
      )}
      <Modal.Footer>
        <Button ref={cancelRef} variant="secondary" onClick={onCancel}>
          {cancelLabel}
        </Button>
        <Button variant="danger" onClick={onConfirm}>
          {confirmLabel}
        </Button>
      </Modal.Footer>
    </Modal>
  );
}
