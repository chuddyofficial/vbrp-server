<script lang="ts">
	interface OfficerTag {
		id: number;
		name: string;
		color: string;
		description?: string;
	}

	interface Props {
		availableTags: OfficerTag[];
		selectedCerts: string[];
		expiry: Record<string, string>;
		onToggle: (tagName: string) => void;
		onExpiryChange: (tagName: string, date: string) => void;
		tip?: (node: HTMLElement, text: string | undefined) => { destroy?: () => void; update?: (text: string | undefined) => void };
		emptyHint?: string;
	}

	let {
		availableTags,
		selectedCerts,
		expiry,
		onToggle,
		onExpiryChange,
		tip,
		emptyHint = "Create tags in Management > Tags",
	}: Props = $props();

	const today = new Date().toISOString().slice(0, 10);

	function expiryLevel(dateStr: string | undefined): "expired" | "expiring_soon" | null {
		if (!dateStr) return null;
		const days = (new Date(dateStr).getTime() - Date.now()) / 86400000;
		if (days < 0) return "expired";
		if (days <= 30) return "expiring_soon";
		return null;
	}
</script>

{#if availableTags.length === 0}
	<div class="no-tags">
		<span class="material-icons no-tags-icon">label_off</span>
		<p>No certifications available.</p>
		<p class="no-tags-hint">{emptyHint}</p>
	</div>
{:else}
	<div class="cert-grid">
		{#each availableTags as certTag (certTag.id)}
			{@const isSelected = selectedCerts.includes(certTag.name)}
			{@const level = expiryLevel(expiry[certTag.name])}
			<div class="cert-row">
				<button
					class="cert-option"
					class:selected={isSelected}
					onclick={() => onToggle(certTag.name)}
					use:tip={certTag.description}
					style="--tag-color: {certTag.color}"
					type="button"
				>
					<span class="cert-check">
						{#if isSelected}
							<span class="material-icons">check_circle</span>
						{:else}
							<span class="material-icons">radio_button_unchecked</span>
						{/if}
					</span>
					<span class="cert-color-dot" style="background: {certTag.color}"></span>
					<span class="cert-label">{certTag.name}</span>
					{#if level === "expired"}
						<span class="cert-expiry-badge cert-expiry-expired">Expired</span>
					{:else if level === "expiring_soon"}
						<span class="cert-expiry-badge cert-expiry-soon">Expiring Soon</span>
					{/if}
				</button>
				{#if isSelected}
					<label class="cert-expiry-field">
						<span class="cert-expiry-label">Expires</span>
						<input
							type="date"
							class="cert-expiry-input"
							min={today}
							value={expiry[certTag.name] || ""}
							onchange={(e) => onExpiryChange(certTag.name, (e.target as HTMLInputElement).value)}
						/>
					</label>
				{/if}
			</div>
		{/each}
	</div>
{/if}

<style>
	.no-tags {
		display: flex;
		flex-direction: column;
		align-items: center;
		justify-content: center;
		padding: 24px 0;
		color: rgba(255, 255, 255, 0.3);
		text-align: center;
	}

	.no-tags-icon {
		font-size: 28px;
		margin-bottom: 8px;
		color: rgba(255, 255, 255, 0.1);
	}

	.no-tags p {
		margin: 0;
		font-size: 11px;
	}

	.no-tags-hint {
		font-size: 10px !important;
		color: rgba(255, 255, 255, 0.2) !important;
		margin-top: 4px !important;
	}

	.cert-grid {
		display: flex;
		flex-direction: column;
		gap: 4px;
	}

	.cert-row {
		display: flex;
		flex-direction: column;
		gap: 4px;
	}

	.cert-option {
		display: flex;
		align-items: center;
		gap: 8px;
		padding: 7px 10px;
		background: transparent;
		border: 1px solid rgba(255, 255, 255, 0.05);
		border-radius: 3px;
		cursor: pointer;
		transition: all 0.1s;
		color: rgba(255, 255, 255, 0.6);
		font-size: 11px;
		width: 100%;
		text-align: left;
		font-family: inherit;
	}

	.cert-option:hover {
		background: rgba(255, 255, 255, 0.03);
		border-color: rgba(255, 255, 255, 0.08);
	}

	.cert-option.selected {
		background: color-mix(in srgb, var(--tag-color) 6%, transparent);
		border-color: color-mix(in srgb, var(--tag-color) 20%, transparent);
		color: rgba(255, 255, 255, 0.85);
	}

	.cert-check {
		display: flex;
		align-items: center;
		flex-shrink: 0;
	}

	.cert-check .material-icons {
		font-size: 16px;
		color: rgba(255, 255, 255, 0.15);
	}

	.cert-option.selected .cert-check .material-icons {
		color: var(--tag-color);
	}

	.cert-color-dot {
		width: 6px;
		height: 6px;
		border-radius: 50%;
		flex-shrink: 0;
	}

	.cert-label {
		font-weight: 500;
		flex: 1;
	}

	.cert-expiry-badge {
		padding: 1px 6px;
		border-radius: 3px;
		font-size: 9px;
		font-weight: 700;
		text-transform: uppercase;
		letter-spacing: 0.3px;
		flex-shrink: 0;
	}

	.cert-expiry-expired {
		background: rgba(239, 68, 68, 0.15);
		color: rgb(252, 165, 165);
	}

	.cert-expiry-soon {
		background: rgba(245, 158, 11, 0.12);
		color: rgb(253, 224, 71);
	}

	.cert-expiry-field {
		display: flex;
		align-items: center;
		gap: 6px;
		padding: 0 10px 4px 32px;
	}

	.cert-expiry-label {
		font-size: 10px;
		color: rgba(255, 255, 255, 0.35);
		flex-shrink: 0;
	}

	.cert-expiry-input {
		background: rgba(255, 255, 255, 0.03);
		border: 1px solid rgba(255, 255, 255, 0.08);
		border-radius: 3px;
		padding: 3px 6px;
		color: rgba(255, 255, 255, 0.8);
		font-size: 11px;
		font-family: inherit;
	}

	.cert-expiry-input:focus {
		outline: none;
		border-color: rgba(var(--accent-rgb), 0.3);
	}
</style>
