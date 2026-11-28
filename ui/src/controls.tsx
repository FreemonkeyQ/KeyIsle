import { ListBox, Select, Switch } from "@heroui/react";
import type { Source } from "./desktop-state";

interface ChoiceProps {
  label: string;
  value: string;
  options: Source[];
  change: (value: string) => void;
  disabled?: boolean;
}
export function Choice({
  label,
  value,
  options,
  change,
  disabled,
}: ChoiceProps) {
  return (
    <Select
      aria-label={label}
      className="choice"
      value={value || "__inherit"}
      isDisabled={disabled}
      onChange={(v) => {
        if (typeof v === "string") change(v === "__inherit" ? "" : v);
      }}
    >
      <Select.Trigger>
        <Select.Value />
        <Select.Indicator />
      </Select.Trigger>
      <Select.Popover>
        <ListBox>
          {options.map((option) => (
            <ListBox.Item
              key={option.id || "__inherit"}
              id={option.id || "__inherit"}
              textValue={option.name}
            >
              {option.name}
              <ListBox.ItemIndicator />
            </ListBox.Item>
          ))}
        </ListBox>
      </Select.Popover>
    </Select>
  );
}
interface ToggleProps {
  label: string;
  value: boolean;
  onChange: (value: boolean) => void;
}
export function Toggle({ label, value, onChange }: ToggleProps) {
  return (
    <Switch size="sm" aria-label={label} isSelected={value} onChange={onChange}>
      <Switch.Content>
        <Switch.Control>
          <Switch.Thumb />
        </Switch.Control>
      </Switch.Content>
    </Switch>
  );
}
export function SettingSwitch(props: ToggleProps) {
  return (
    <div className="setting-line">
      <strong>{props.label}</strong>
      <Toggle {...props} />
    </div>
  );
}
