import { type SubmitEvent, useId, useState } from "react";
import { Alert, Button, Col, Form, InputGroup, Row } from "react-bootstrap";
import "bootstrap-icons/font/bootstrap-icons.css";
import { ExtensionOptions } from "@/domain/extension-options";
import type { Server } from "@/domain/server";
import { formatPath, fromServerFormValues, type ServerFormValues, serverUrl, toServerFormValues } from "@/options/models/server-form";
import i18n from "@/platform/i18n";
import { AlertProps } from "@/shared/ui/alert-props";
import { ConfirmDialog } from "@/shared/ui/confirm-dialog";
import { useExtensionOptions } from "@/shared/ui/extension-options-provider";
import { useFormValues } from "@/shared/ui/use-form-values";

interface Props {
  server: Server;
  deleteServer: (server: Server) => Promise<void>;
}

const VALIDATION_TIMEOUT = 1500; // 1,5 s
const MAX_PORT = 49151;

// The fields the form requires, invalid as the browser's own validation judges them.
function invalidFields(values: ServerFormValues) {
  return {
    name: values.name === "",
    host: values.host === "",
    port: !Number.isInteger(values.port) || values.port < 0 || values.port > MAX_PORT,
    path: values.path === "",
  };
}

function ServerOptionsTab({ server, deleteServer }: Props) {
  const { updateExtensionOptions } = useExtensionOptions();
  // Lives outside the form so that the confirmation stays visible when the saved server restarts the form.
  const [alertProps, setAlertProps] = useState(AlertProps.none());

  const save = async (values: ServerFormValues) => {
    try {
      await updateExtensionOptions((options) => ExtensionOptions.withServer(options, fromServerFormValues(server.uuid, values)));
      setAlertProps(AlertProps.success(i18n("serverOptionsSuccess")));
    } catch (error) {
      console.error(error);
      setAlertProps(AlertProps.error(i18n("serverOptionsError")));
    }
  };

  const remove = async () => {
    try {
      await deleteServer(server);
    } catch (error) {
      console.error(error);
      setAlertProps(AlertProps.error(i18n("serverOptionsDeleteError")));
    }
  };

  // The form restarts from the server whenever it changes: when saved, or when changed elsewhere.
  return (
    <ServerOptionsForm
      key={JSON.stringify(server)}
      server={server}
      alertProps={alertProps}
      onCloseAlert={() => setAlertProps(AlertProps.none())}
      onSave={save}
      onDelete={remove}
    />
  );
}

interface ServerOptionsFormProps {
  server: Server;
  alertProps: AlertProps;
  onCloseAlert: () => void;
  onSave: (values: ServerFormValues) => Promise<void>;
  onDelete: () => Promise<void>;
}

function ServerOptionsForm({ server, alertProps, onCloseAlert, onSave, onDelete }: ServerOptionsFormProps) {
  const [values, set] = useFormValues(() => toServerFormValues(server));
  const [validated, setValidated] = useState(false);
  const [showPassword, setShowPassword] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const invalid = invalidFields(values);
  // The options page keeps every server's form mounted, one per tab: the ids are prefixed per form so that each label,
  // error and control points to a field of its own form.
  const idPrefix = useId();
  const fieldId = (name: string) => `${idPrefix}${name}`;

  async function onSubmitSaveServer(formEvent: SubmitEvent<HTMLFormElement>) {
    formEvent.preventDefault();
    const form = formEvent.currentTarget;
    setValidated(true);
    if (form.checkValidity()) {
      await onSave(values);
      window.setTimeout(() => setValidated(false), VALIDATION_TIMEOUT);
    } else {
      // Focus goes to the first field to fix, which reads out its error message.
      form.querySelector<HTMLElement>("input:invalid, textarea:invalid")?.focus();
    }
  }

  // The props of a required field: its error is shown and linked to it once the form has been submitted. It is linked only
  // then, because screen readers read a description even when it is hidden.
  const requiredField = (field: keyof typeof invalid) => {
    const showError = validated && invalid[field];
    return {
      required: true,
      "aria-invalid": showError,
      "aria-describedby": showError ? fieldId(`form-server-${field}-feedback`) : undefined,
    };
  };

  const feedback = (field: keyof typeof invalid, message: string) => (
    <Form.Control.Feedback id={fieldId(`form-server-${field}-feedback`)} type="invalid">
      {message}
    </Form.Control.Feedback>
  );

  return (
    <Form className="p-3" noValidate validated={validated} onSubmit={(fe) => onSubmitSaveServer(fe)}>
      {alertProps.show && (
        <Row className="mb-3">
          <Col>
            <Alert variant={alertProps.variant} className="mb-0" onClose={onCloseAlert} closeLabel={i18n("alertClose")} dismissible>
              {alertProps.message}
            </Alert>
          </Col>
        </Row>
      )}
      {/* The fields go side by side only when there is room: on a narrow window or a zoomed page, they stack. */}
      <Row className="mb-3 gy-3">
        <Form.Group as={Col} xs={12} sm={6} controlId={fieldId("form-server-name")}>
          <Form.Label>{i18n("serverOptionsName")}</Form.Label>
          <Form.Control type="text" value={values.name} {...requiredField("name")} onChange={(e) => set("name", e.target.value)} />
          {feedback("name", i18n("serverOptionsInvalidFeedback"))}
        </Form.Group>
        <Form.Group as={Col} xs={12} sm={6} controlId={fieldId("form-server-host")}>
          <Form.Label>{i18n("serverOptionsHost")}</Form.Label>
          <Form.Control type="text" value={values.host} {...requiredField("host")} onChange={(e) => set("host", e.target.value)} />
          {feedback("host", i18n("serverOptionsInvalidFeedback"))}
        </Form.Group>
      </Row>

      <Row className="mb-3 gy-3">
        <Form.Group as={Col} xs={12} sm={6} controlId={fieldId("form-server-port")}>
          <Form.Label>{i18n("serverOptionsPort")}</Form.Label>
          <Form.Control
            type="number"
            min={0}
            max={MAX_PORT}
            value={values.port}
            {...requiredField("port")}
            onChange={(e) => set("port", Number.parseInt(e.target.value, 10))}
          />
          {feedback("port", i18n("serverOptionsPortInvalidFeedback"))}
        </Form.Group>

        <Form.Group as={Col} xs={12} sm={6} controlId={fieldId("form-server-path")}>
          <Form.Label>{i18n("serverOptionsPath")}</Form.Label>
          <Form.Control type="text" value={values.path} {...requiredField("path")} onChange={(e) => set("path", formatPath(e.target.value))} />
          {feedback("path", i18n("serverOptionsInvalidFeedback"))}
        </Form.Group>
      </Row>

      <Row className="mb-3 gy-3">
        <Form.Group as={Col} xs={12} sm={6} controlId={fieldId("form-server-secure")}>
          <Form.Label>{i18n("serverOptionsSecureConnection")}</Form.Label>
          <Form.Check checked={values.secure} onChange={(e) => set("secure", e.target.checked)} />
        </Form.Group>

        <Form.Group as={Col} xs={12} sm={6} controlId={fieldId("form-server-url")}>
          <Form.Label>{i18n("serverOptionsUrl")}</Form.Label>
          <Form.Control type="text" value={serverUrl(values)?.toString() ?? ""} disabled={true} />
        </Form.Group>
      </Row>

      <Row className="mb-3">
        <Form.Group as={Col} controlId={fieldId("form-server-secret")}>
          <Form.Label>{i18n("serverOptionsSecret")}</Form.Label>
          <InputGroup>
            <Form.Control type={showPassword ? "text" : "password"} value={values.secret} onChange={(e) => set("secret", e.target.value)} />
            <Button
              variant="outline-secondary"
              aria-label={i18n("serverOptionsShowSecret")}
              aria-pressed={showPassword}
              aria-controls={fieldId("form-server-secret")}
              onClick={() => setShowPassword(!showPassword)}
            >
              <i className={showPassword ? "bi-eye-slash" : "bi-eye"} aria-hidden="true" />
            </Button>
          </InputGroup>
          <Form.Text muted>{i18n("serverOptionsSecretDescription")}</Form.Text>
        </Form.Group>
      </Row>

      <Row className="mb-3">
        <Form.Group as={Col} controlId={fieldId("form-rpc-parameters")}>
          <Form.Label>{i18n("serverOptionsRpcParameters")}</Form.Label>
          <Form.Control as="textarea" rows={3} placeholder="split: 5" value={values.rpcParameters} onChange={(e) => set("rpcParameters", e.target.value)} />
          <Form.Text>{i18n("serverOptionsRpcParametersDescription")}</Form.Text>
        </Form.Group>
      </Row>

      {/* The incognito fields form a group named by its legend: its RPC parameters are told apart from the ones above. */}
      <fieldset>
        <legend className="d-flex align-items-center my-3 fs-6">
          <span className="flex-grow-1 border-top" aria-hidden="true" />
          <span className="px-2 small text-nowrap">{i18n("serverOptionsIncognitoMode")}</span>
          <span className="flex-grow-1 border-top" aria-hidden="true" />
        </legend>

        <Row className="mb-3">
          <Form.Group controlId={fieldId("form-im-automatically-purge-downloads")}>
            <Form.Check
              label={i18n("serverOptionsAutomaticallyPurgeDownloads")}
              checked={values.incognitoAutomaticallyPurgeDownloads}
              onChange={(e) => set("incognitoAutomaticallyPurgeDownloads", e.target.checked)}
            />
          </Form.Group>
        </Row>

        <Row className="mb-3">
          <Form.Group controlId={fieldId("form-im-overwrite-rpc-parameters")}>
            <Form.Check
              label={i18n("serverOptionsOverwriteRpcParameters")}
              checked={values.incognitoOverwriteRpcParameters}
              onChange={(e) => set("incognitoOverwriteRpcParameters", e.target.checked)}
            />
          </Form.Group>
        </Row>

        <Row className="mb-3">
          <Form.Group as={Col} controlId={fieldId("form-im-rpc-parameters")}>
            <Form.Label>{i18n("serverOptionsRpcParameters")}</Form.Label>
            <Form.Control
              as="textarea"
              rows={3}
              placeholder="split: 5"
              disabled={!values.incognitoOverwriteRpcParameters}
              value={values.incognitoRpcParameters}
              onChange={(e) => set("incognitoRpcParameters", e.target.value)}
            />
            <Form.Text>{i18n("serverOptionsRpcParametersDescription")}</Form.Text>
          </Form.Group>
        </Row>
      </fieldset>

      <Row className="mb-3">
        <Col xs={12} sm={12}>
          <Button type="submit" variant="primary">
            {i18n("serverOptionsSave")}
          </Button>
          <Button variant="danger" className="ms-2" onClick={() => setConfirmDelete(true)}>
            {i18n("serverOptionsDelete")}
          </Button>
          <ConfirmDialog
            show={confirmDelete}
            question={i18n("serverOptionsDeleteConfirm", server.name)}
            detail={i18n("serverOptionsDeleteConfirmDetail")}
            confirmLabel={i18n("serverOptionsDelete")}
            cancelLabel={i18n("serverCancel")}
            onConfirm={() => {
              setConfirmDelete(false);
              void onDelete();
            }}
            onCancel={() => setConfirmDelete(false)}
          />
        </Col>
      </Row>
    </Form>
  );
}

export default ServerOptionsTab;
