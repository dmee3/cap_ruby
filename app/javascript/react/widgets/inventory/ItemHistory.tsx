import React, { useState } from 'react'
import Button from '../../components/Button'
import Card from '../../components/Card'
import EmptyState from '../../components/EmptyState'
import Field, { TextInput } from '../../components/Field'
import AuditRow, { AuditEntry } from '../../components/AuditRow'
import { operatorLabel } from '../../components/RuleSentence'
import { historyDate } from '../../../utilities/history_dates'
import { csrfHeaders, jsonHeaders } from '../../../utilities/api'

export type ItemHistoryPayload = {
  item: {
    id: number
    category_id: number
    category_name: string
    name: string
    quantity: number
  }
  alert: { id: number; operator: string; threshold: number; user_name: string } | null
  entries: Array<{
    id: number
    change: number
    previous_quantity: number
    performed_on: string
    user_name: string
  }>
  can_manage_alerts: boolean
}

const toEntry = (row: ItemHistoryPayload['entries'][number]): AuditEntry => ({
  id: row.id,
  change: row.change,
  previousQuantity: row.previous_quantity,
  performedOn: row.performed_on,
  userName: row.user_name,
})

const ItemHistory = ({ payload }: { payload: ItemHistoryPayload }) => {
  const { alert, entries, can_manage_alerts: canManageAlerts } = payload
  const [name, setName] = useState(payload.item.name)
  const item = { ...payload.item, name }
  const first = entries[entries.length - 1]

  return (
    <div className="flex flex-col gap-4">
      <nav className="text-body-sm text-secondary">
        <a href="/inventory/categories" className="text-accent-primary underline underline-offset-2">
          Stock
        </a>
        {' / '}
        {item.category_name}
      </nav>

      <div className="flex flex-wrap items-end justify-between gap-4">
        <ItemName item={item} onRenamed={setName} />
        <div className="flex gap-6 sm:ml-auto">
          <span className="flex flex-col sm:items-end">
            <span className="text-label uppercase text-secondary">On hand</span>
            <span className="font-mono text-metric tabular-nums text-primary">{item.quantity}</span>
          </span>
        </div>
      </div>

      <Card variant="section" title="Alert">
        {alert ? (
          <p className="m-0 text-body text-primary">
            {item.name} is watched: when it {operatorLabel(alert.operator)} {alert.threshold},{' '}
            {alert.user_name} gets an email.{' '}
            {canManageAlerts && (
              <a href="/inventory/email_rules" className="text-accent-primary underline underline-offset-2">
                Edit alert
              </a>
            )}
          </p>
        ) : (
          <p className="m-0 text-body text-secondary">
            No alert set.{' '}
            {canManageAlerts && (
              <a
                href={`/inventory/email_rules/new?inventory_item_id=${item.id}`}
                className="text-accent-primary underline underline-offset-2"
              >
                Tell us when to warn you
              </a>
            )}
          </p>
        )}
      </Card>

      <Card
        variant="list"
        title="History"
        count={
          entries.length === 0
            ? undefined
            : `${entries.length} ${entries.length === 1 ? 'change' : 'changes'}`
        }
      >
        {entries.length === 0 ? (
          <EmptyState
            title="Nothing has changed yet"
            body={`The next time someone counts ${item.name}, it shows up here with their name on it.`}
          />
        ) : (
          <ul className="flex flex-col">
            {entries.map((row) => (
              <AuditRow key={row.id} entry={toEntry(row)} />
            ))}
          </ul>
        )}
      </Card>

      {first && (
        <p className="text-caption text-secondary">
          This item started at {first.previous_quantity + first.change} when {first.user_name} added
          it on {historyDate(first.performed_on)}.
        </p>
      )}

      <DeleteItem item={item} entryCount={entries.length} />
    </div>
  )
}

const ItemName = ({
  item,
  onRenamed,
}: {
  item: ItemHistoryPayload['item']
  onRenamed: (name: string) => void
}) => {
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(item.name)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const open = () => {
    setDraft(item.name)
    setError(null)
    setEditing(true)
  }

  const save = (e: React.FormEvent) => {
    e.preventDefault()
    const name = draft.trim()
    if (name === item.name) {
      setEditing(false)
      return
    }

    setBusy(true)
    setError(null)
    fetch(`/api/inventory/categories/${item.category_id}/items/${item.id}`, {
      method: 'PUT',
      headers: jsonHeaders(),
      body: JSON.stringify({ item: { name } }),
    })
      .then(async (resp) => {
        // Only a 422 explains itself; the endpoint's other errors talk about counts.
        if (resp.status === 422) {
          const body = await resp.json()
          setError(body.errors[0])
          return
        }
        if (!resp.ok) throw resp
        onRenamed(name)
        setEditing(false)
      })
      .catch(() => {
        setError(`Couldn't rename ${item.name}. Try again, and tell an admin if it keeps failing.`)
      })
      .finally(() => setBusy(false))
  }

  if (!editing) {
    return (
      <div className="flex min-w-0 flex-wrap items-baseline gap-x-3">
        <h1 className="m-0 text-h1 text-primary">{item.name}</h1>
        <Button variant="link" className="min-h-[44px]" aria-label={`Rename ${item.name}`} onClick={open}>
          Rename
        </Button>
      </div>
    )
  }

  return (
    <form onSubmit={save} className="flex min-w-0 max-w-[480px] flex-1 basis-[280px] flex-col gap-3">
      <Field label="Item name" error={error}>
        <TextInput
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Escape' && !busy) setEditing(false)
          }}
          disabled={busy}
          autoFocus
        />
      </Field>
      <div className="flex gap-3">
        <Button type="submit" size="lg" fullWidthBelow={false} disabled={busy}>
          {busy ? 'Saving…' : 'Save'}
        </Button>
        <Button
          variant="secondary"
          size="lg"
          fullWidthBelow={false}
          disabled={busy}
          onClick={() => setEditing(false)}
        >
          Cancel
        </Button>
      </div>
    </form>
  )
}

// Deleting sits at the bottom of the item's own page, never beside a stepper:
// counting and destroying are different jobs and shouldn't share a surface.
const DeleteItem = ({
  item,
  entryCount,
}: {
  item: ItemHistoryPayload['item']
  entryCount: number
}) => {
  const [confirming, setConfirming] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const remove = () => {
    setBusy(true)
    fetch(`/api/inventory/categories/${item.category_id}/items/${item.id}`, {
      method: 'DELETE',
      headers: csrfHeaders(),
    })
      .then((resp) => {
        if (!resp.ok) throw resp
        window.location.href = '/inventory/categories'
      })
      .catch(() => {
        setError(`Couldn't delete ${item.name}. Try again, and tell an admin if it keeps failing.`)
        setBusy(false)
      })
  }

  return (
    <div className="border-t border-border-default pt-4">
      {!confirming ? (
        <Button variant="link" tone="danger" className="min-h-[44px]" onClick={() => setConfirming(true)}>
          Delete {item.name}
        </Button>
      ) : (
        <div className="flex flex-col gap-3">
          <p className="m-0 text-body text-primary">
            Delete {item.name}? It leaves the stock list.
            {entryCount > 0 &&
              ` Its ${entryCount} recorded ${entryCount === 1 ? 'change stays' : 'changes stay'}, and an admin can restore it.`}
          </p>
          {error && <p className="m-0 text-body-sm text-danger-fg">{error}</p>}
          <div className="flex flex-wrap gap-3">
            <Button variant="danger" size="lg" onClick={remove} disabled={busy}>
              {busy ? 'Deleting…' : 'Delete item'}
            </Button>
            <Button variant="secondary" size="lg" onClick={() => setConfirming(false)}>
              Keep it
            </Button>
          </div>
        </div>
      )}
    </div>
  )
}

export default ItemHistory
