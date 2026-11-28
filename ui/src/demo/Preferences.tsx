import { useState } from 'react';
import { ArrowRightLeft, SlidersHorizontal } from 'lucide-react';
import { SourcePicker } from './SessionPicker';
import { SettingSwitch, Toggle } from '../controls';
import type { Source } from './rules';

export function Preferences() {
  const [automatic, setAutomatic] = useState(true);
  const [fallback, setFallback] = useState<Source>('ABC');
  const [delay, setDelay] = useState(100);
  const [remember, setRemember] = useState(false);
  const [menuBar, setMenuBar] = useState(true);

  return (
    <aside aria-label="Switching preferences">
      <section className="automation-card" data-active={automatic}>
        <div className="keyboard-art" aria-hidden="true">
          {[10, 10, 9, 7].map((count, row) => <div key={row}>{Array.from({ length: count }, (_, key) => <i key={key} />)}</div>)}
        </div>
        <span className="automation-icon"><ArrowRightLeft size={19} /></span>
        <h2>Automatic switching</h2>
        <div className="automation-state">
          <span role="status"><i />{automatic ? 'Enabled' : 'Paused'}</span>
          <Toggle label="Automatic switching" value={automatic} onChange={setAutomatic} />
        </div>
      </section>
      <section className="settings-panel panel">
        <div className="heading-title"><SlidersHorizontal size={18} /><h2>Preferences</h2></div>
        <div className="field-group">
          <h3>Default input source</h3>
          <p>Used when no rule matches.</p>
          <SourcePicker label="Default input source" value={fallback} onChange={setFallback} />
        </div>
        <div className="field-group">
          <h3>Switch delay</h3>
          <p>Wait after changing applications.</p>
          <input aria-label="Switch delay" type="range" min={0} max={1000} step={1} value={delay} onChange={e=>setDelay(e.currentTarget.valueAsNumber)}/><output>{delay} ms</output>
        </div>
        <div className="setting-switches">
          <SettingSwitch label="Remember last source" value={remember} onChange={setRemember} />
          <SettingSwitch label="Show in menu bar" value={menuBar} onChange={setMenuBar} />
        </div>
      </section>
    </aside>
  );
}
