<script lang="ts">
	import { onMount } from "svelte";
	import { fetchNui } from "../utils/fetchNui";
	import { isEnvBrowser } from "../utils/misc";
	import { NUI_EVENTS } from "../constants/nuiEvents";
	import { globalNotifications } from "../services/notificationService.svelte";
	import { formatDateTime, formatRelative, toDate } from "../utils/datetime";
	import type { AuthService } from "../services/authService.svelte";

	let { authService, tabService }: { authService?: AuthService; tabService?: any } = $props();

	interface Application {
		id: number;
		citizenid: string;
		character_name: string;
		discord: string;
		answers: {
			age?: string;
			whyJoin?: string;
			priorExperience?: string;
			availability?: string;
			scenarioAnswer?: string;
		};
		status: "pending" | "approved" | "denied";
		submitted_at: string;
		reviewed_at?: string;
		reviewed_by?: string;
		denied_at?: string;
		review_notes?: string;
	}

	let applications = $state<Application[]>([]);
	let isLoading = $state(false);
	let statusFilter = $state<"pending" | "approved" | "denied" | "all">("pending");
	let searchQuery = $state("");

	let selectedApp = $state<Application | null>(null);
	let showDetailModal = $state(false);
	let showDenyModal = $state(false);
	let denyNotes = $state("");
	let isProcessing = $state(false);
	let loadFailed = $state(false);

	let canManage = $derived(authService?.hasPermission("applications_manage") ?? false);

	let filteredApplications = $derived.by(() => {
		const query = searchQuery.trim().toLowerCase();
		if (!query) return applications;
		return applications.filter(({ character_name, discord, citizenid }) =>
			[character_name, discord, citizenid].some((val) => (val || "").toLowerCase().includes(query)),
		);
	});

	// Global pending/approved/denied split across ALL applications, independent
	// of the current status filter — comes straight from the server (see
	// ps-mdt:server:getApplications) since `applications` only ever holds the
	// currently filtered page and can't be used to derive a global total.
	let counts = $state({ pending: 0, approved: 0, denied: 0 });
	let totalCount = $derived(counts.pending + counts.approved + counts.denied);

	function getStatusClass(status: string): string {
		switch (status) {
			case "pending":
				return "status-pending";
			case "approved":
				return "status-approved";
			case "denied":
				return "status-denied";
			default:
				return "";
		}
	}

	type WaitLevel = "critical" | "warning" | "normal";

	// How long a PENDING application has been waiting for review. Mirrors the
	// urgency treatment used on the Warrants list (expiry countdown) so a
	// backlog is visible at a glance instead of buried in a timestamp column.
	function waitingInfo(app: Application): { label: string; level: WaitLevel } | null {
		if (app.status !== "pending") return null;
		const submitted = toDate(app.submitted_at);
		if (!submitted) return null;
		const hours = (Date.now() - submitted.getTime()) / 3600000;
		if (hours >= 72) return { label: "Waiting 3+ days", level: "critical" };
		if (hours >= 24) return { label: "Waiting 1+ day", level: "warning" };
		return null;
	}

	onMount(() => {
		if (isEnvBrowser()) {
			applications = [
				{
					id: 1,
					citizenid: "ABC12345",
					character_name: "John Smith",
					discord: "johnsmith#0001",
					answers: {
						age: "27",
						whyJoin: "I want to serve and protect the city of Los Santos.",
						priorExperience: "2 years as a security guard.",
						availability: "Evenings EST, weekends",
						scenarioAnswer: "I would report it to Internal Affairs immediately.",
					},
					status: "pending",
					submitted_at: new Date().toISOString(),
				},
				{
					id: 2,
					citizenid: "DEF67890",
					character_name: "Jane Doe",
					discord: "janedoe#0002",
					answers: {
						age: "24",
						whyJoin: "Family tradition of law enforcement service.",
						priorExperience: "None.",
						availability: "Weekdays after 6pm",
						scenarioAnswer: "Document everything and escalate to a supervisor.",
					},
					status: "approved",
					submitted_at: new Date(Date.now() - 86400000).toISOString(),
					reviewed_at: new Date().toISOString(),
					reviewed_by: "Chief Anderson",
				},
				{
					id: 3,
					citizenid: "GHI13579",
					character_name: "Marcus Webb",
					discord: "mwebb#4521",
					answers: {
						age: "31",
						whyJoin: "Former military, looking to continue serving the community.",
						priorExperience: "4 years US Army MP.",
						availability: "Flexible, mostly nights",
						scenarioAnswer: "Intervene if safe, report through the chain of command, document everything.",
					},
					status: "pending",
					submitted_at: new Date(Date.now() - 4 * 86400000).toISOString(),
				},
			];
			counts = { pending: 2, approved: 1, denied: 0 };
		} else {
			loadApplications();
		}
	});

	async function loadApplications() {
		isLoading = true;
		loadFailed = false;
		try {
			// No mock fallback here on purpose: a hung/erroring server callback must
			// surface as a visible failure, not silently render as "0 applications"
			// after the fetchNui timeout (that ambiguity is exactly what made a dead
			// backend look identical to an empty inbox).
			const response = await fetchNui<{
				success: boolean;
				applications: Application[];
				counts?: { pending: number; approved: number; denied: number };
				message?: string;
			} | null>(NUI_EVENTS.APPLICATIONS.GET_APPLICATIONS, { status: statusFilter });
			if (response?.success) {
				applications = Array.isArray(response.applications) ? response.applications : [];
				if (response.counts) counts = response.counts;
			} else {
				loadFailed = true;
				globalNotifications.error(response?.message || "Failed to load applications");
				applications = [];
			}
		} catch {
			loadFailed = true;
			globalNotifications.error("Failed to load applications");
			applications = [];
		} finally {
			isLoading = false;
		}
	}

	function setStatusFilter(status: typeof statusFilter) {
		statusFilter = status;
		if (!isEnvBrowser()) loadApplications();
	}

	function openDetail(app: Application) {
		selectedApp = app;
		showDetailModal = true;
	}

	function closeDetail() {
		showDetailModal = false;
		selectedApp = null;
	}

	async function approveApplication() {
		if (!selectedApp) return;
		isProcessing = true;
		try {
			const response = await fetchNui<{ success: boolean; message?: string }>(
				NUI_EVENTS.APPLICATIONS.APPROVE_APPLICATION,
				{ id: selectedApp.id },
			);
			if (response?.success) {
				globalNotifications.success(response.message || "Application approved");
				applications = applications.map((a) => (a.id === selectedApp!.id ? { ...a, status: "approved" } : a));
				counts = { ...counts, pending: Math.max(0, counts.pending - 1), approved: counts.approved + 1 };
				closeDetail();
			} else {
				globalNotifications.error(response?.message || "Failed to approve application");
			}
		} catch {
			globalNotifications.error("Failed to approve application");
		} finally {
			isProcessing = false;
		}
	}

	function openDenyModal() {
		denyNotes = "";
		showDenyModal = true;
	}

	function closeDenyModal() {
		showDenyModal = false;
		denyNotes = "";
	}

	async function denyApplication() {
		if (!selectedApp) return;
		isProcessing = true;
		try {
			const response = await fetchNui<{ success: boolean; message?: string }>(
				NUI_EVENTS.APPLICATIONS.DENY_APPLICATION,
				{ id: selectedApp.id, notes: denyNotes.trim() || undefined },
			);
			if (response?.success) {
				globalNotifications.success(response.message || "Application denied");
				applications = applications.map((a) => (a.id === selectedApp!.id ? { ...a, status: "denied" } : a));
				counts = { ...counts, pending: Math.max(0, counts.pending - 1), denied: counts.denied + 1 };
				closeDenyModal();
				closeDetail();
			} else {
				globalNotifications.error(response?.message || "Failed to deny application");
			}
		} catch {
			globalNotifications.error("Failed to deny application");
		} finally {
			isProcessing = false;
		}
	}

	function refreshData() {
		if (!isEnvBrowser()) loadApplications();
	}
</script>

<div class="applications-page">
	<div class="stat-strip">
		<button class="stat-tile" class:active={statusFilter === "pending"} onclick={() => setStatusFilter("pending")}>
			<span class="stat-value stat-pending">{counts.pending}</span>
			<span class="stat-label">Pending Review</span>
		</button>
		<button class="stat-tile" class:active={statusFilter === "approved"} onclick={() => setStatusFilter("approved")}>
			<span class="stat-value stat-approved">{counts.approved}</span>
			<span class="stat-label">Approved</span>
		</button>
		<button class="stat-tile" class:active={statusFilter === "denied"} onclick={() => setStatusFilter("denied")}>
			<span class="stat-value stat-denied">{counts.denied}</span>
			<span class="stat-label">Denied</span>
		</button>
		<button class="stat-tile" class:active={statusFilter === "all"} onclick={() => setStatusFilter("all")}>
			<span class="stat-value">{totalCount}</span>
			<span class="stat-label">Total on File</span>
		</button>
	</div>

	<div class="topbar">
		<input
			type="text"
			placeholder="Search by name, discord or citizen ID..."
			bind:value={searchQuery}
			class="search-input"
		/>
		<div class="filter-tabs">
			<button class="filter-tab" class:active={statusFilter === "pending"} onclick={() => setStatusFilter("pending")}>Pending</button>
			<button class="filter-tab" class:active={statusFilter === "approved"} onclick={() => setStatusFilter("approved")}>Approved</button>
			<button class="filter-tab" class:active={statusFilter === "denied"} onclick={() => setStatusFilter("denied")}>Denied</button>
			<button class="filter-tab" class:active={statusFilter === "all"} onclick={() => setStatusFilter("all")}>All</button>
		</div>
		<div class="topbar-right">
			<span class="result-count">{filteredApplications.length} application{filteredApplications.length !== 1 ? "s" : ""}</span>
			<button class="btn-secondary" onclick={refreshData} disabled={isLoading}>
				{isLoading ? "Loading..." : "Refresh"}
			</button>
		</div>
	</div>

	<div class="content-area">
		<div class="table-header">
			<span class="col-header">Character</span>
			<span class="col-header">Discord</span>
			<span class="col-header">Submitted</span>
			<span class="col-header">Status</span>
		</div>

		<div class="table-body">
			{#if isLoading}
				<div class="empty-state">
					<div class="loading-spinner"></div>
					<p>Loading applications...</p>
				</div>
			{:else if loadFailed}
				<div class="empty-state">
					<p class="empty-title empty-title-error">Couldn't Load Applications</p>
					<p class="empty-sub">
						The server didn't return application data. This usually means the <code>mdt_applications</code> table hasn't been created yet, or you don't have the <code>applications_manage</code> permission.
					</p>
					<button class="btn-secondary" onclick={refreshData}>Try Again</button>
				</div>
			{:else if filteredApplications.length === 0}
				<div class="empty-state">
					<p class="empty-title">No Applications Found</p>
					<p class="empty-sub">
						{searchQuery ? "No applications match your search criteria." : "There are no applications in this category."}
					</p>
				</div>
			{:else}
				{#each filteredApplications as app (app.id)}
					<!-- svelte-ignore a11y_click_events_have_key_events -->
					<!-- svelte-ignore a11y_no_static_element_interactions -->
					<div class="table-row clickable" onclick={() => openDetail(app)}>
						<span class="cell-name">{app.character_name || "Unknown"}</span>
						<span class="cell-discord">{app.discord || "-"}</span>
						<span class="cell-date" title={formatDateTime(app.submitted_at, "Unknown")}>
							{formatRelative(app.submitted_at)}
						</span>
						<span class="cell-status">
							<span class="status-pill {getStatusClass(app.status)}">{app.status}</span>
							{#if waitingInfo(app)}
								{@const wait = waitingInfo(app)}
								<span class="wait-badge wait-{wait!.level}">{wait!.label}</span>
							{/if}
						</span>
					</div>
				{/each}
			{/if}
		</div>
	</div>
</div>

<!-- Detail Modal -->
{#if showDetailModal && selectedApp}
	<!-- svelte-ignore a11y_click_events_have_key_events -->
	<!-- svelte-ignore a11y_no_static_element_interactions -->
	<div class="modal-overlay" onclick={closeDetail}>
		<div class="modal-container" onclick={(e) => e.stopPropagation()}>
			<div class="modal-header">
				<div class="modal-title-area">
					<span class="modal-title">{selectedApp.character_name || "Unknown"}</span>
					<span class="modal-subtitle">{selectedApp.discord || "No discord"} &bull; {selectedApp.citizenid}</span>
				</div>
				<button class="modal-close" onclick={closeDetail}>
					<span class="material-icons">close</span>
				</button>
			</div>

			<div class="modal-body">
				<div class="detail-row">
					<span class="detail-label">Status</span>
					<span class="status-pill {getStatusClass(selectedApp.status)}">{selectedApp.status}</span>
				</div>
				<div class="detail-row">
					<span class="detail-label">Submitted</span>
					<span class="detail-value">{formatDateTime(selectedApp.submitted_at, "Unknown")}</span>
				</div>
				{#if selectedApp.reviewed_by}
					<div class="detail-row">
						<span class="detail-label">Reviewed By</span>
						<span class="detail-value">{selectedApp.reviewed_by} ({formatDateTime(selectedApp.reviewed_at, "Unknown")})</span>
					</div>
				{/if}
				{#if selectedApp.status === "denied" && selectedApp.review_notes}
					<div class="detail-row">
						<span class="detail-label">Denial Notes</span>
						<span class="detail-value">{selectedApp.review_notes}</span>
					</div>
				{/if}

				<div class="answers-divider"></div>

				<div class="answer-block">
					<span class="answer-label">Age</span>
					<p class="answer-text">{selectedApp.answers?.age || "-"}</p>
				</div>
				<div class="answer-block">
					<span class="answer-label">Why do you want to join the LSPD?</span>
					<p class="answer-text">{selectedApp.answers?.whyJoin || "-"}</p>
				</div>
				<div class="answer-block">
					<span class="answer-label">Prior Experience</span>
					<p class="answer-text">{selectedApp.answers?.priorExperience || "-"}</p>
				</div>
				<div class="answer-block">
					<span class="answer-label">Availability / Timezone</span>
					<p class="answer-text">{selectedApp.answers?.availability || "-"}</p>
				</div>
				<div class="answer-block">
					<span class="answer-label">Scenario Response</span>
					<p class="answer-text">{selectedApp.answers?.scenarioAnswer || "-"}</p>
				</div>
			</div>

			<div class="modal-footer">
				<button class="btn-cancel" onclick={closeDetail}>Close</button>
				{#if canManage && selectedApp.status === "pending"}
					<button class="btn-deny" onclick={openDenyModal} disabled={isProcessing}>Deny</button>
					<button class="btn-save" onclick={approveApplication} disabled={isProcessing}>
						{isProcessing ? "Processing..." : "Approve"}
					</button>
				{/if}
			</div>
		</div>
	</div>
{/if}

<!-- Deny Notes Modal -->
{#if showDenyModal && selectedApp}
	<!-- svelte-ignore a11y_click_events_have_key_events -->
	<!-- svelte-ignore a11y_no_static_element_interactions -->
	<div class="modal-overlay" onclick={closeDenyModal}>
		<div class="modal-container small" onclick={(e) => e.stopPropagation()}>
			<div class="modal-header">
				<div class="modal-title-area">
					<span class="modal-title">Deny Application</span>
					<span class="modal-subtitle">{selectedApp.character_name || "Unknown"}</span>
				</div>
				<button class="modal-close" onclick={closeDenyModal}>
					<span class="material-icons">close</span>
				</button>
			</div>

			<div class="modal-body">
				<label class="boss-label" for="denyNotesInput">Reason (optional)</label>
				<textarea
					id="denyNotesInput"
					class="notes-input"
					bind:value={denyNotes}
					placeholder="Optional notes for the applicant / records..."
					rows="4"
					maxlength="2000"
				></textarea>
			</div>

			<div class="modal-footer">
				<button class="btn-cancel" onclick={closeDenyModal}>Cancel</button>
				<button class="btn-deny-confirm" onclick={denyApplication} disabled={isProcessing}>
					{isProcessing ? "Processing..." : "Confirm Denial"}
				</button>
			</div>
		</div>
	</div>
{/if}

<style>
	.applications-page {
		display: flex;
		flex-direction: column;
		height: 100%;
		background: var(--card-dark-bg);
		color: rgba(255, 255, 255, 0.9);
		overflow: hidden;
	}

	.stat-strip {
		display: grid;
		grid-template-columns: repeat(4, 1fr);
		gap: 1px;
		background: rgba(255, 255, 255, 0.06);
		flex-shrink: 0;
	}

	.stat-tile {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 2px;
		background: var(--card-dark-bg);
		border: none;
		border-bottom: 2px solid transparent;
		padding: 10px 16px;
		cursor: pointer;
		text-align: left;
		transition: background 0.1s, border-color 0.1s;
	}

	.stat-tile:hover {
		background: rgba(255, 255, 255, 0.02);
	}

	.stat-tile.active {
		border-bottom-color: rgba(var(--accent-rgb), 0.6);
		background: rgba(var(--accent-rgb), 0.04);
	}

	.stat-value {
		font-size: 20px;
		font-weight: 700;
		color: rgba(255, 255, 255, 0.9);
		line-height: 1.1;
		font-variant-numeric: tabular-nums;
	}

	.stat-value.stat-pending {
		color: rgb(253, 224, 71);
	}

	.stat-value.stat-approved {
		color: rgb(110, 231, 183);
	}

	.stat-value.stat-denied {
		color: rgb(252, 165, 165);
	}

	.stat-label {
		font-size: 9px;
		font-weight: 600;
		text-transform: uppercase;
		letter-spacing: 0.5px;
		color: rgba(255, 255, 255, 0.35);
	}

	.topbar {
		display: flex;
		align-items: center;
		gap: 14px;
		padding: 0 16px;
		height: 42px;
		flex-shrink: 0;
		border-bottom: 1px solid rgba(255, 255, 255, 0.06);
	}

	.search-input {
		flex: 1;
		max-width: 320px;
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

	.filter-tabs {
		display: flex;
		gap: 2px;
	}

	.filter-tab {
		background: none;
		border: 1px solid rgba(255, 255, 255, 0.06);
		border-radius: 3px;
		padding: 4px 10px;
		color: rgba(255, 255, 255, 0.4);
		font-size: 10px;
		font-weight: 600;
		text-transform: uppercase;
		letter-spacing: 0.3px;
		cursor: pointer;
		transition: all 0.1s;
		margin-left: 4px;
	}

	.filter-tab:hover {
		color: rgba(255, 255, 255, 0.7);
	}

	.filter-tab.active {
		background: rgba(var(--accent-rgb), 0.1);
		border-color: rgba(var(--accent-rgb), 0.25);
		color: rgba(var(--accent-text-rgb), 0.9);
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

	.content-area {
		flex: 1;
		min-height: 0;
		overflow: hidden;
		display: flex;
		flex-direction: column;
	}

	.table-header {
		display: grid;
		grid-template-columns: 1.3fr 1fr 1fr 1.3fr;
		gap: 8px;
		padding: 8px 16px;
		border-bottom: 1px solid rgba(255, 255, 255, 0.06);
	}

	.col-header {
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

	.table-row {
		display: grid;
		grid-template-columns: 1.3fr 1fr 1fr 1.3fr;
		gap: 8px;
		padding: 9px 16px;
		border-bottom: 1px solid rgba(255, 255, 255, 0.03);
		font-size: 11px;
		align-items: center;
		transition: background 0.1s;
	}

	.table-row.clickable {
		cursor: pointer;
	}

	.table-row.clickable:hover {
		background: rgba(255, 255, 255, 0.03);
	}

	.table-row:last-child {
		border-bottom: none;
	}

	.cell-name {
		font-weight: 500;
		font-size: 11px;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}

	.cell-discord,
	.cell-date {
		color: rgba(255, 255, 255, 0.4);
		font-size: 10px;
	}

	.cell-status {
		display: flex;
		align-items: center;
		flex-wrap: wrap;
		gap: 4px;
	}

	.status-pill {
		display: inline-block;
		padding: 2px 8px;
		border-radius: 3px;
		font-size: 9px;
		font-weight: 600;
		text-transform: uppercase;
		letter-spacing: 0.3px;
	}

	.status-pending {
		background: rgba(245, 158, 11, 0.12);
		color: rgb(253, 224, 71);
		border: 1px solid rgba(245, 158, 11, 0.2);
	}

	.status-approved {
		background: rgba(16, 185, 129, 0.12);
		color: rgb(110, 231, 183);
		border: 1px solid rgba(16, 185, 129, 0.2);
	}

	.status-denied {
		background: rgba(239, 68, 68, 0.12);
		color: rgb(252, 165, 165);
		border: 1px solid rgba(239, 68, 68, 0.2);
	}

	.wait-badge {
		display: inline-block;
		padding: 2px 6px;
		border-radius: 3px;
		font-size: 8px;
		font-weight: 700;
		text-transform: uppercase;
		letter-spacing: 0.3px;
	}

	.wait-badge.wait-warning {
		background: rgba(245, 158, 11, 0.1);
		color: rgb(253, 224, 71);
	}

	.wait-badge.wait-critical {
		background: rgba(239, 68, 68, 0.15);
		color: rgb(252, 165, 165);
	}

	.empty-state {
		display: flex;
		flex-direction: column;
		align-items: center;
		justify-content: center;
		height: 200px;
		text-align: center;
		color: rgba(255, 255, 255, 0.35);
		gap: 4px;
	}

	.empty-title {
		font-size: 14px;
		font-weight: 600;
		color: rgba(255, 255, 255, 0.4);
		margin: 0 0 4px;
	}

	.empty-title-error {
		color: rgb(252, 165, 165);
	}

	.empty-sub {
		font-size: 11px;
		color: rgba(255, 255, 255, 0.35);
		margin: 0;
		max-width: 420px;
	}

	.empty-sub code {
		background: rgba(255, 255, 255, 0.06);
		padding: 1px 5px;
		border-radius: 3px;
		font-size: 10px;
	}

	.empty-state .btn-secondary {
		margin-top: 8px;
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

	/* Modals */
	.modal-overlay {
		position: fixed;
		top: 0;
		left: 0;
		width: 100%;
		height: 100%;
		background: rgba(0, 0, 0, 0.6);
		display: flex;
		align-items: center;
		justify-content: center;
		z-index: 1000;
	}

	.modal-container {
		background: var(--card-dark-bg);
		border: 1px solid rgba(255, 255, 255, 0.08);
		border-radius: 6px;
		width: 500px;
		max-height: 80vh;
		display: flex;
		flex-direction: column;
		box-shadow: 0 20px 60px rgba(0, 0, 0, 0.5);
	}

	.modal-container.small {
		width: 420px;
	}

	.modal-header {
		display: flex;
		align-items: center;
		justify-content: space-between;
		padding: 12px 16px;
		border-bottom: 1px solid rgba(255, 255, 255, 0.06);
	}

	.modal-title-area {
		display: flex;
		flex-direction: column;
		gap: 1px;
	}

	.modal-title {
		font-size: 12px;
		font-weight: 600;
		color: rgba(255, 255, 255, 0.85);
	}

	.modal-subtitle {
		font-size: 10px;
		color: rgba(255, 255, 255, 0.3);
	}

	.modal-close {
		background: none;
		border: none;
		color: rgba(255, 255, 255, 0.3);
		cursor: pointer;
		padding: 4px;
		border-radius: 3px;
		transition: all 0.1s;
		display: flex;
		align-items: center;
	}

	.modal-close:hover {
		color: rgba(255, 255, 255, 0.7);
		background: rgba(255, 255, 255, 0.04);
	}

	.modal-close .material-icons {
		font-size: 16px;
	}

	.modal-body {
		padding: 14px 16px;
		overflow-y: auto;
		flex: 1;
		display: flex;
		flex-direction: column;
		gap: 10px;
	}

	.detail-row {
		display: flex;
		align-items: center;
		gap: 10px;
		font-size: 11px;
	}

	.detail-label {
		color: rgba(255, 255, 255, 0.35);
		min-width: 100px;
		font-weight: 600;
		text-transform: uppercase;
		font-size: 9px;
		letter-spacing: 0.4px;
	}

	.detail-value {
		color: rgba(255, 255, 255, 0.7);
	}

	.answers-divider {
		height: 1px;
		background: rgba(255, 255, 255, 0.06);
		margin: 4px 0 6px;
	}

	.answer-block {
		display: flex;
		flex-direction: column;
		gap: 4px;
	}

	.answer-label {
		font-size: 10px;
		font-weight: 600;
		color: rgba(255, 255, 255, 0.5);
	}

	.answer-text {
		font-size: 11px;
		color: rgba(255, 255, 255, 0.75);
		line-height: 1.5;
		white-space: pre-wrap;
		word-break: break-word;
		background: rgba(255, 255, 255, 0.02);
		border: 1px solid rgba(255, 255, 255, 0.04);
		border-radius: 4px;
		padding: 8px 10px;
	}

	.boss-label {
		font-size: 11px;
		font-weight: 600;
		color: rgba(255, 255, 255, 0.7);
	}

	.notes-input {
		width: 100%;
		background: rgba(255, 255, 255, 0.03);
		border: 1px solid rgba(255, 255, 255, 0.08);
		border-radius: 4px;
		padding: 8px 10px;
		color: rgba(255, 255, 255, 0.85);
		font-size: 12px;
		resize: vertical;
		margin-top: 6px;
	}

	.notes-input:focus {
		outline: none;
		border-color: rgba(var(--accent-rgb), 0.3);
	}

	.modal-footer {
		display: flex;
		justify-content: flex-end;
		gap: 6px;
		padding: 10px 16px;
		border-top: 1px solid rgba(255, 255, 255, 0.06);
	}

	.btn-cancel {
		background: transparent;
		border: 1px solid rgba(255, 255, 255, 0.06);
		border-radius: 3px;
		padding: 4px 12px;
		color: rgba(255, 255, 255, 0.4);
		font-size: 10px;
		font-weight: 500;
		cursor: pointer;
		transition: all 0.1s;
	}

	.btn-cancel:hover {
		color: rgba(255, 255, 255, 0.7);
		border-color: rgba(255, 255, 255, 0.1);
	}

	.btn-save {
		background: rgba(16, 185, 129, 0.1);
		border: 1px solid rgba(16, 185, 129, 0.25);
		border-radius: 3px;
		padding: 5px 16px;
		color: rgb(110, 231, 183);
		font-size: 10px;
		font-weight: 600;
		cursor: pointer;
		transition: all 0.1s;
	}

	.btn-save:hover:not(:disabled) {
		background: rgba(16, 185, 129, 0.18);
	}

	.btn-save:disabled {
		opacity: 0.4;
		cursor: not-allowed;
	}

	.btn-deny {
		background: rgba(239, 68, 68, 0.08);
		border: 1px solid rgba(239, 68, 68, 0.2);
		border-radius: 3px;
		padding: 5px 16px;
		color: rgba(239, 68, 68, 0.8);
		font-size: 10px;
		font-weight: 600;
		cursor: pointer;
		transition: all 0.1s;
	}

	.btn-deny:hover:not(:disabled) {
		background: rgba(239, 68, 68, 0.15);
	}

	.btn-deny:disabled {
		opacity: 0.4;
		cursor: not-allowed;
	}

	.btn-deny-confirm {
		background: rgba(239, 68, 68, 0.15);
		border: 1px solid rgba(239, 68, 68, 0.25);
		border-radius: 3px;
		padding: 5px 16px;
		color: rgba(239, 68, 68, 0.9);
		font-size: 10px;
		font-weight: 600;
		cursor: pointer;
		transition: all 0.1s;
	}

	.btn-deny-confirm:hover:not(:disabled) {
		background: rgba(239, 68, 68, 0.25);
	}

	.btn-deny-confirm:disabled {
		opacity: 0.4;
		cursor: not-allowed;
	}
</style>
