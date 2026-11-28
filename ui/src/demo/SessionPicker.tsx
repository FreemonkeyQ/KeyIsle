import { Choice } from "../controls";
import { sources, type Source } from "./rules";

export function SourcePicker({
  label,
  visibleLabel,
  value,
  onChange,
}: {
  label: string;
  visibleLabel?: string;
  value: Source;
  onChange: (v: Source) => void;
}) {
  return (
    <div>
      {visibleLabel && <span>{visibleLabel}</span>}
      <Choice
        label={label}
        value={value}
        options={sources.map((id) => ({ id, name: id }))}
        change={(v) => {
          const source = sources.find((s) => s === v);
          if (source) onChange(source);
        }}
      />
    </div>
  );
}
