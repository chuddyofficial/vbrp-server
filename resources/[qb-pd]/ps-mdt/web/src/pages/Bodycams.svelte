<script lang="ts">
	import { onMount } from "svelte";
	import { fetchNui } from "../utils/fetchNui";
	import { isEnvBrowser } from "../utils/misc";
	import { NUI_EVENTS } from "../constants/nuiEvents";
	import { globalNotifications } from "../services/notificationService.svelte";

	let bodycams = $state<Bodycam[]>([]);
	let isLoading = $state(false);
	let searchQuery = $state("");

	type Bodycam = {
		id: number | string;
		officerName: string;
		callsign: string;
		rank: string;
		isOnline: boolean;
		viewerCount: number;
	};

	type GetBodycamsResponse = {
		data?: Bodycam[];
		[key: string]: any;
	};

	let filter = $state<"all" | "live" | "off">("all");

	let filteredBodycams = $derived.by(() => {
		const query = searchQuery.trim().toLowerCase();
		let list = !query
			? bodycams
			: bodycams.filter(
					(bodycam) =>
						String(bodycam.officerName || "").toLowerCase().includes(query) ||
						String(bodycam.callsign || "").toLowerCase().includes(query) ||
						String(bodycam.rank || "").toLowerCase().includes(query),
				);
		if (filter === "live") list = list.filter((b) => b.isOnline);
		else if (filter === "off") list = list.filter((b) => !b.isOnline);
		// live cameras first, then by call sign
		return [...list].sort(
			(a, b) => Number(!!b.isOnline) - Number(!!a.isOnline) || String(a.callsign || "").localeCompare(String(b.callsign || "")),
		);
	});

	let liveCount = $derived(bodycams.filter((b) => b.isOnline).length);
	let offlineCount = $derived(bodycams.filter((b) => !b.isOnline).length);
	let watching = $derived(bodycams.reduce((sum, b) => sum + (Number(b.viewerCount) || 0), 0));

	function initials(name: string): string {
		return String(name || "").split(/\s+/).map((w) => w[0] || "").join("").slice(0, 2).toUpperCase() || "?";
	}
	async function loadBodycams() {
		if (isEnvBrowser()) {
			return;
		}

		try {
			isLoading = true;
			const response = await fetchNui<GetBodycamsResponse>(
				NUI_EVENTS.BODYCAM.GET_BODYCAMS,
				{},
				[],
			);
			bodycams =
				response.data ??
				(Array.isArray(response) ? response : []) ??
				[];
		} catch (error) {
			globalNotifications.error("Failed to load bodycams");
			bodycams = [];
		} finally {
			isLoading = false;
		}
	}

	onMount(() => {
		if (isEnvBrowser()) {
			bodycams = [
				{
					id: "001",
					officerName: "John Smith",
					callsign: "401",
					rank: "Chief",
					isOnline: true,
					viewerCount: 5,
				},
				{
					id: "002",
					officerName: "Sarah Johnson",
					callsign: "405",
					rank: "Sergeant",
					isOnline: true,
					viewerCount: 0,
				},
				{
					id: "003",
					officerName: "Michael Davis",
					callsign: "455",
					rank: "Deputy",
					isOnline: false,
					viewerCount: 0,
				},
				{
					id: "004",
					officerName: "Emily Brown",
					callsign: "496",
					rank: "Officer",
					isOnline: true,
					viewerCount: 2,
				},
				{
					id: "005",
					officerName: "Robert Wilson",
					callsign: "431",
					rank: "Sergeant",
					isOnline: true,
					viewerCount: 0,
				},
				{
					id: "006",
					officerName: "Lisa Garcia",
					callsign: "402",
					rank: "Assistant Chief",
					isOnline: false,
					viewerCount: 0,
				},
			];
		} else {
			loadBodycams();
		}
	});

	function viewBodycam(bodycam: any) {
		fetchNui(NUI_EVENTS.BODYCAM.VIEW_BODYCAM, bodycam.id);
	}
</script>

<div class="bodycams-page">
	<div class="bc-hero">
		<div class="bc-title">
			<span class="bc-rec"></span>
			<div><h2>Bodycams</h2><p>Live officer body cameras</p></div>
		</div>
		<div class="bc-stats">
			<div class="bc-stat"><b>{liveCount}</b><span>Live now</span></div>
			<div class="bc-stat"><b>{offlineCount}</b><span>Offline</span></div>
			<div class="bc-stat"><b>{watching}</b><span>Watching</span></div>
		</div>
	</div>

	<div class="topbar">
		<input
			type="text"
			placeholder="Search by name, callsign or rank..."
			bind:value={searchQuery}
			class="search-input"
		/>
		<div class="bc-tabs">
			<button class="bc-tab" class:active={filter === "all"} onclick={() => (filter = "all")}>All</button>
			<button class="bc-tab" class:active={filter === "live"} onclick={() => (filter = "live")}>Live</button>
			<button class="bc-tab" class:active={filter === "off"} onclick={() => (filter = "off")}>Offline</button>
		</div>
		<div class="topbar-right">
			<span class="result-count">{filteredBodycams.length} officer{filteredBodycams.length !== 1 ? "s" : ""}</span>
			<button class="btn-secondary" onclick={loadBodycams} disabled={isLoading}>
				{isLoading ? "Loading..." : "Refresh"}
			</button>
		</div>
	</div>

	<div class="list-panel">
		<div class="bc-grid">
			{#if isLoading && bodycams.length === 0}
				<div class="empty-state">
					<div class="loading-spinner"></div>
					<p>Loading bodycams...</p>
				</div>
			{:else if filteredBodycams.length === 0}
				<div class="empty-state">
					<p class="empty-title">No Bodycams Found</p>
					<p class="empty-sub">
						{searchQuery || filter !== "all"
							? "No officers match your search or filter."
							: "No officers with bodycams are currently on duty."}
					</p>
				</div>
			{:else}
				{#each filteredBodycams as bodycam (bodycam.id)}
					<div class="bc-card" class:live={bodycam.isOnline}>
						<div class="bc-top">
							<span class="bc-chip"><i class="bc-dot"></i> <span>{bodycam.isOnline ? "LIVE" : "OFFLINE"}</span></span>
							<span class="bc-eyes">{bodycam.viewerCount > 0 ? `${bodycam.viewerCount} watching` : ""}</span>
						</div>
						<div class="bc-avatar">{initials(bodycam.officerName)}</div>
						<div class="bc-callsign">{bodycam.callsign || "--"}</div>
						<div class="bc-name">{bodycam.officerName || "Unknown"}</div>
						<div class="bc-rank">{bodycam.rank || ""}</div>
						{#if bodycam.isOnline}
							<button class="view-btn" onclick={() => viewBodycam(bodycam)}>
								<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>
								Watch live
							</button>
						{:else}
							<div class="bc-off">Camera offline</div>
						{/if}
					</div>
				{/each}
			{/if}
		</div>
	</div>
</div>
<style>
	.bodycams-page {
		display: flex;
		flex-direction: column;
		height: 100%;
		background: var(--card-dark-bg);
		color: rgba(255, 255, 255, 0.9);
		overflow: hidden;
	}

	.topbar {
		display: flex;
		align-items: center;
		gap: 10px;
		padding: 0 16px;
		height: 42px;
		flex-shrink: 0;
		border-bottom: 1px solid rgba(255, 255, 255, 0.06);
	}

	.search-input {
		flex: 1;
		max-width: 360px;
		background: transparent;
		border: none;
		padding: 0;
		color: rgba(255, 255, 255, 0.8);
		font-size: 12px;
	}

	.search-input:focus {
		outline: none;
	}

	.search-input::placeholder {
		color: rgba(255, 255, 255, 0.2);
	}

	.topbar-right {
		display: flex;
		align-items: center;
		gap: 8px;
		margin-left: auto;
	}

	.result-count {
		color: rgba(255, 255, 255, 0.2);
		font-size: 10px;
	}

	.btn-secondary {
		background: transparent;
		border: 1px solid rgba(255, 255, 255, 0.06);
		border-radius: 3px;
		padding: 4px 10px;
		color: rgba(255, 255, 255, 0.4);
		font-size: 10px;
		font-weight: 500;
		cursor: pointer;
		transition: all 0.1s;
	}

	.btn-secondary:hover:not(:disabled) {
		color: rgba(255, 255, 255, 0.7);
		border-color: rgba(255, 255, 255, 0.1);
	}

	.btn-secondary:disabled {
		opacity: 0.3;
		cursor: not-allowed;
	}

	.list-panel {
		flex: 1;
		min-height: 0;
		background: transparent;
		border: none;
		border-radius: 0;
		display: flex;
		flex-direction: column;
		overflow: hidden;
	}

	.table-header {
		display: grid;
		grid-template-columns: 80px 1.5fr 1fr 80px 70px 80px;
		gap: 8px;
		padding: 8px 16px;
		border-bottom: 1px solid rgba(255, 255, 255, 0.06);
		font-size: 9px;
		font-weight: 600;
		text-transform: uppercase;
		letter-spacing: 0.6px;
		color: rgba(255, 255, 255, 0.35);
	}

	.table-body {
		flex: 1;
		overflow-y: auto;
	}

	.table-body::-webkit-scrollbar {
		width: 4px;
	}

	.table-body::-webkit-scrollbar-track {
		background: transparent;
	}

	.table-body::-webkit-scrollbar-thumb {
		background: rgba(255, 255, 255, 0.06);
		border-radius: 2px;
	}

	.table-row {
		display: grid;
		grid-template-columns: 80px 1.5fr 1fr 80px 70px 80px;
		gap: 8px;
		padding: 7px 16px;
		border-bottom: 1px solid rgba(255, 255, 255, 0.03);
		font-size: 11px;
		align-items: center;
		transition: background 0.1s;
	}

	.table-row:hover {
		background: rgba(255, 255, 255, 0.02);
	}

	.table-row:last-child {
		border-bottom: none;
	}

	.col-name {
		font-weight: 500;
		color: rgba(255, 255, 255, 0.85);
		font-size: 11px;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}

	.col-rank {
		color: rgba(255, 255, 255, 0.35);
		font-size: 10px;
	}

	.col-viewers {
		text-align: center;
	}

	.col-action {
		text-align: right;
	}

	.callsign-tag {
		font-size: 10px;
		font-weight: 600;
		color: rgba(255, 255, 255, 0.35);
		font-family: monospace;
		background: rgba(255, 255, 255, 0.03);
		padding: 1px 6px;
		border-radius: 3px;
	}

	.pill {
		display: inline-flex;
		align-items: center;
		padding: 1px 6px;
		border-radius: 3px;
		font-size: 9px;
		font-weight: 600;
	}

	.pill-green {
		background: rgba(16, 185, 129, 0.08);
		color: rgba(110, 231, 183, 0.8);
		border: 1px solid rgba(16, 185, 129, 0.1);
	}

	.pill-grey {
		background: rgba(255, 255, 255, 0.03);
		color: rgba(255, 255, 255, 0.4);
		border: 1px solid rgba(255, 255, 255, 0.05);
	}

	.viewer-count {
		color: rgba(255, 255, 255, 0.6);
		font-weight: 500;
		font-size: 11px;
	}

	.muted {
		color: rgba(255, 255, 255, 0.15);
	}

	.view-btn {
		display: inline-flex;
		align-items: center;
		gap: 4px;
		background: rgba(var(--accent-rgb), 0.06);
		color: rgba(var(--accent-text-rgb), 0.7);
		border: 1px solid rgba(var(--accent-rgb), 0.1);
		padding: 2px 8px;
		border-radius: 3px;
		font-size: 10px;
		font-weight: 500;
		cursor: pointer;
		transition: all 0.1s;
	}

	.view-btn:hover {
		background: rgba(var(--accent-rgb), 0.12);
		color: rgba(var(--accent-text-rgb), 0.9);
	}

	.empty-state {
		display: flex;
		flex-direction: column;
		align-items: center;
		justify-content: center;
		height: 300px;
		text-align: center;
		color: rgba(255, 255, 255, 0.35);
	}

	.empty-title {
		font-size: 14px;
		font-weight: 600;
		color: rgba(255, 255, 255, 0.4);
		margin: 0 0 4px;
	}

	.empty-sub {
		font-size: 11px;
		color: rgba(255, 255, 255, 0.35);
		margin: 0;
	}

	.loading-spinner {
		width: 24px;
		height: 24px;
		border: 2px solid rgba(255, 255, 255, 0.06);
		border-left: 2px solid rgba(var(--accent-rgb), 0.5);
		border-radius: 50%;
		animation: spin 0.8s linear infinite;
		margin-bottom: 10px;
	}

	@keyframes spin {
		0% { transform: rotate(0deg); }
		100% { transform: rotate(360deg); }
	}

		/* Card grid redesign */
	.bc-hero{display:flex;align-items:center;justify-content:space-between;gap:16px;padding:14px 18px;flex-shrink:0;border-bottom:1px solid rgba(255,255,255,.06);background:linear-gradient(180deg,rgba(96,165,250,.07),transparent)}
	.bc-title{display:flex;align-items:center;gap:12px}
	.bc-rec{width:12px;height:12px;flex:none;border-radius:50%;background:#ef4444;box-shadow:0 0 0 4px rgba(239,68,68,.18),0 0 14px rgba(239,68,68,.7);animation:bcPulse 1.6s ease-in-out infinite}
	@keyframes bcPulse{50%{opacity:.35}}
	.bc-title h2{margin:0;font-size:16px;font-weight:700;letter-spacing:.4px;color:rgba(255,255,255,.95)}
	.bc-title p{margin:2px 0 0;font-size:11px;color:rgba(255,255,255,.4)}
	.bc-stats{display:flex;gap:10px}
	.bc-stat{min-width:84px;padding:6px 14px;display:flex;flex-direction:column;align-items:center;border-radius:8px;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.07)}
	.bc-stat b{font-size:19px;font-weight:700;line-height:1.1;color:rgba(255,255,255,.92);font-variant-numeric:tabular-nums}
	.bc-stat:first-child b{color:#4ade80}
	.bc-stat span{font-size:9px;font-weight:600;letter-spacing:.9px;text-transform:uppercase;color:rgba(255,255,255,.4)}

	.bc-tabs{display:flex;gap:4px;margin-left:14px}
	.bc-tab{background:transparent;border:1px solid rgba(255,255,255,.07);color:rgba(255,255,255,.45);font-size:10px;font-weight:600;padding:4px 13px;border-radius:99px;cursor:pointer;transition:all .12s}
	.bc-tab:hover{color:rgba(255,255,255,.8);border-color:rgba(255,255,255,.15)}
	.bc-tab.active{color:#fff;background:rgba(96,165,250,.18);border-color:rgba(96,165,250,.55)}

	.bc-grid{flex:1;min-height:0;overflow-y:auto;padding:16px 18px 20px;display:grid;grid-template-columns:repeat(auto-fill,minmax(210px,1fr));gap:14px;align-content:start}
	.bc-grid::-webkit-scrollbar{width:4px}.bc-grid::-webkit-scrollbar-track{background:transparent}.bc-grid::-webkit-scrollbar-thumb{background:rgba(255,255,255,.1);border-radius:2px}
	.bc-grid .empty-state{grid-column:1/-1}

	.bc-card{position:relative;display:flex;flex-direction:column;align-items:center;gap:3px;padding:12px 14px 14px;border-radius:12px;background:rgba(255,255,255,.03);border:1px solid rgba(255,255,255,.07);transition:transform .14s,border-color .14s,box-shadow .14s}
	.bc-card.live{background:linear-gradient(180deg,rgba(34,197,94,.09),rgba(255,255,255,.025));border-color:rgba(34,197,94,.35)}
	.bc-card.live:hover{transform:translateY(-3px);border-color:rgba(74,222,128,.75);box-shadow:0 8px 24px rgba(0,0,0,.35),0 0 18px rgba(34,197,94,.15)}
	.bc-top{display:flex;justify-content:space-between;align-items:center;width:100%;margin-bottom:10px}
	.bc-chip{display:inline-flex;align-items:center;gap:6px;padding:3px 9px;font-size:9px;font-weight:700;letter-spacing:1px;border-radius:99px;background:rgba(255,255,255,.06);color:rgba(255,255,255,.45)}
	.bc-card.live .bc-chip{background:rgba(34,197,94,.15);color:#4ade80}
	.bc-dot{width:6px;height:6px;border-radius:50%;background:currentColor}
	.bc-card.live .bc-dot{animation:bcPulse 1.6s ease-in-out infinite}
	.bc-eyes{font-size:10px;color:rgba(255,255,255,.5)}
	.bc-avatar{width:56px;height:56px;display:flex;align-items:center;justify-content:center;border-radius:50%;font-size:18px;font-weight:700;letter-spacing:1px;color:rgba(255,255,255,.55);background:rgba(255,255,255,.05);border:2px solid rgba(255,255,255,.08)}
	.bc-card.live .bc-avatar{color:#fff;background:linear-gradient(135deg,#2563eb,#60a5fa);border-color:rgba(147,197,253,.65);box-shadow:0 0 16px rgba(96,165,250,.35)}
	.bc-callsign{margin-top:8px;font-family:monospace;font-size:15px;font-weight:700;letter-spacing:1.6px;color:#60a5fa}
	.bc-card:not(.live) .bc-callsign{color:rgba(255,255,255,.38)}
	.bc-name{font-size:12.5px;font-weight:600;color:rgba(255,255,255,.92);text-align:center}
	.bc-card:not(.live) .bc-name{color:rgba(255,255,255,.55)}
	.bc-rank{margin-bottom:10px;font-size:10px;color:rgba(255,255,255,.4);text-align:center}
	.bc-card .view-btn{width:100%;display:flex;align-items:center;justify-content:center;gap:7px;padding:8px 10px;font-size:11px;font-weight:600;color:#fff;background:linear-gradient(135deg,#16a34a,#22c55e);border:1px solid rgba(134,239,172,.4);border-radius:7px;cursor:pointer;transition:filter .12s,box-shadow .12s}
	.bc-card .view-btn:hover{filter:brightness(1.12);box-shadow:0 0 14px rgba(34,197,94,.45)}
	.bc-off{width:100%;padding:8px;text-align:center;font-size:10px;color:rgba(255,255,255,.3);border:1px dashed rgba(255,255,255,.1);border-radius:7px}

</style>
