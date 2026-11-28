import { useRef, useState } from 'react';
import { Button, Dropdown, Input, Label, Modal, TextField } from '@heroui/react';
import { Check, Ellipsis, Layers2, Plus, Trash2, Type } from 'lucide-react';

import { applicationIcon, initialRules, type Rule, type Source } from './rules';
import { SourcePicker } from './SessionPicker';
import { Toggle } from '../controls';

function AddRule({ onAdd }: { onAdd: (app: string, source: Source) => void }) {
  const [name, setName] = useState('');
  const [source, setSource] = useState<Source>('ABC');
  const [open, setOpen] = useState(false);
  function openChange(next: boolean) {
    setOpen(next);
    if (next) {
      setName('');
      setSource('ABC');
    }
  }
  return (
    <Modal isOpen={open} onOpenChange={openChange}>
      <Button size="sm" variant="primary"><Plus size={15} />Add rule</Button>
      <Modal.Backdrop>
        <Modal.Container>
          <Modal.Dialog aria-label="Add application rule" className="add-dialog">
            <Modal.Header><Modal.Heading>Add application rule</Modal.Heading></Modal.Header>
            <form onSubmit={event => {
              event.preventDefault();
              if (!name.trim()) return;
              onAdd(name.trim(), source);
              setOpen(false);
            }}>
              <Modal.Body>
                <TextField autoFocus isRequired value={name} onChange={setName}>
                  <Label>Application name</Label>
                  <Input placeholder="Application name" />
                </TextField>
                <SourcePicker label="New rule input source" visibleLabel="Input source" value={source} onChange={setSource} />
              </Modal.Body>
              <Modal.Footer>
                <Button type="button" variant="tertiary" onPress={() => setOpen(false)}>Cancel</Button>
                <Button type="submit" isDisabled={!name.trim()}>Add rule</Button>
              </Modal.Footer>
            </form>
          </Modal.Dialog>
        </Modal.Container>
      </Modal.Backdrop>
    </Modal>
  );
}

export function RuleList() {
  const [rules, setRules] = useState(initialRules);
  const [selected, setSelected] = useState<number | undefined>(0);
  const nextId = useRef(rules.length);
  const list = useRef<HTMLDivElement>(null);
  const enabled = rules.filter(rule => rule.enabled).length;
  function update(id: number, patch: Partial<Pick<Rule, 'enabled' | 'matchTitle' | 'source'>>) {
    setSelected(id);
    setRules(current => current.map(rule => rule.id === id ? { ...rule, ...patch } : rule));
  }

  function remove(id: number) {
    const index = rules.findIndex(rule => rule.id === id);
    if (id === selected) setSelected((rules[index + 1] ?? rules[index - 1])?.id);
    setRules(current => current.filter(rule => rule.id !== id));
  }

  return (
    <section className="rule-panel panel" aria-labelledby="rules-heading">
      <div className="panel-heading">
        <div className="heading-title"><Layers2 size={18} /><h2 id="rules-heading">Application rules</h2></div>
        <AddRule onAdd={(app, source) => {
          const id = nextId.current++;
          setRules(current => [...current, { id, app, source, enabled: true, matchTitle: false }]);
          setSelected(id);
          requestAnimationFrame(() => list.current?.scrollTo({ top: list.current.scrollHeight }));
        }} />
      </div>
      <div className="list-scroll" ref={list}>
        <div className="column-head rule-grid" aria-hidden="true">
          <span>Application</span><span>Input source</span><span>Enabled</span><span />
        </div>
        <div aria-label="Application rules">
          {!rules.length && <p>No application rules</p>}
          {rules.map(rule => {
            const { Icon, tone } = applicationIcon(rule.app);
            return (
              <div key={rule.id} data-selected={selected===rule.id} className="rule-grid rule-row" onClick={()=>setSelected(rule.id)}>
                <div>
                  <span className={'app-icon tone-' + tone}><Icon aria-hidden="true" /></span>
                  <div className="app-name">
                    <strong>{rule.app}</strong>
                    {rule.matchTitle && <small>Matches window title</small>}
                  </div>
                </div>
                <SourcePicker label={rule.app + ' input source'} value={rule.source} onChange={source => update(rule.id, { source })} />
                <div className="rule-toggle"><Toggle label={'Enable ' + rule.app} value={rule.enabled} onChange={value => update(rule.id, { enabled: value })} /></div>
                <Dropdown>
                  <Button isIconOnly size="sm" variant="ghost" aria-label={'Actions for ' + rule.app}><Ellipsis size={17} /></Button>
                  <Dropdown.Popover placement="bottom end">
                    <Dropdown.Menu aria-label="Rule actions" onAction={action => {
                      if (action === 'title') update(rule.id, { matchTitle: !rule.matchTitle });
                      if (action === 'remove') remove(rule.id);
                    }}>
                      <Dropdown.Item id="title" textValue="Match window title"><Type size={15} />Match window title{rule.matchTitle && <Check size={15} />}</Dropdown.Item>
                      <Dropdown.Item id="remove" textValue="Remove rule" variant="danger"><Trash2 size={15} />Remove rule</Dropdown.Item>
                    </Dropdown.Menu>
                  </Dropdown.Popover>
                </Dropdown>
              </div>
            );
          })}
        </div>
      </div>
      <div className="list-footer" role="status">
        <span className="count-dot" />{enabled} of {rules.length} rules enabled
      </div>
    </section>
  );
}
