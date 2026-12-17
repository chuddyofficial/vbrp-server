const resourceName = () => (typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'qb-management');

function callServer(name, payload) {
    return axios.post(`https://${resourceName()}/callback`, { name, payload: payload || {} }).then((r) => r.data);
}

const ACHIEVEMENT_LABELS = {
    hours_100: 'Worked 100 Hours',
    perfect_attendance: 'Perfect Attendance',
    employee_of_month: 'Employee of the Month',
    top_seller: 'Top Seller',
    manager_choice: "Manager's Choice",
};

const PERMISSION_LABELS = {
    hire: 'Hire', fire: 'Fire', promote: 'Promote', payroll: 'Payroll', withdraw: 'Withdraw', deposit: 'Deposit',
    edit_employees: 'Edit Employees', view_reports: 'View Reports', inventory: 'Inventory', invoices: 'Invoices',
    applications: 'Applications', scheduling: 'Scheduling', settings: 'Settings', announcements: 'Announcements',
};

const managementApp = Vue.createApp({
    data() {
        return {
            isOpen: false,
            orgType: null,
            orgName: null,
            tab: 'dashboard',
            business: null,
            grade: 0,
            isBoss: false,
            permissions: {},
            stats: {},
            recentActivity: [],
            toasts: [],
            announcementPopup: null,

            showSharedPicker: false,
            mySharedAccounts: [],
            newSharedLabel: '',
            newSharedAmount: 0,
            showInvitePanel: false,
            inviteCitizenId: '',

            clockedIn: false,
            myHours: { secondsToday: 0, secondsTotal: 0 },
            attendance: {},

            employees: [],
            employeeSearch: '',
            employeeSort: 'rank',
            showHirePanel: false,
            nearbyPlayers: [],
            hireTarget: null,

            profile: null,
            profileTab: 'info',
            reviewForm: { attendance: 5, professionalism: 5, activity: 5, teamwork: 5 },
            noteForm: '',
            warningForm: '',
            achievementForm: null,
            achievementOptions: ACHIEVEMENT_LABELS,

            payrollPreview: [],

            finance: { ledgers: {} },
            ledgerNames: ['checking', 'savings', 'petty_cash', 'payroll_reserve', 'emergency_fund'],
            moneyLedger: 'checking',
            moneyAmount: 0,
            moneyReason: '',
            transferFrom: 'checking',
            transferTo: 'savings',
            transferAmount: 0,
            transactions: [],

            invoices: [],
            invoiceForm: { citizenid: '', reason: '', amount: 0 },
            myInvoices: [],
            swapForm: { shiftId: null, swapWithCitizenId: '' },
            acceptSwapShiftId: '',

            inventoryData: { currentStock: [], lowStock: [], popular: [] },
            purchaseForm: { itemName: '', quantity: 1 },
            purchaseOrders: [],

            schedule: [],
            myShifts: [],
            shiftForm: { citizenid: '', startsAt: '', endsAt: '' },
            leaveForm: { startsAt: '', endsAt: '', reason: '' },
            leaveRequests: [],

            applications: [],

            revenueData: [],
            expenseData: [],

            settingsForm: {},
            rankPermissions: [],
            permissionList: Object.keys(PERMISSION_LABELS),
            announcementForm: '',
        };
    },
    computed: {
        isShared() {
            return this.orgType === 'shared';
        },
        tabTitle() {
            const titles = {
                dashboard: 'Dashboard', employees: 'Employees', timeclock: 'Time Clock', payroll: 'Payroll',
                finance: 'Finance', invoices: 'Invoices', inventory: 'Inventory', scheduling: 'Scheduling',
                applications: 'Applications', analytics: 'Analytics', settings: 'Settings', mystuff: 'My Stuff',
            };
            return titles[this.tab] || '';
        },
        filteredEmployees() {
            let list = [...this.employees];
            if (this.employeeSearch) {
                const q = this.employeeSearch.toLowerCase();
                list = list.filter((e) => e.name.toLowerCase().includes(q));
            }
            if (this.employeeSort === 'name') {
                list.sort((a, b) => a.name.localeCompare(b.name));
            } else {
                list.sort((a, b) => b.grade - a.grade);
            }
            return list;
        },
        revenuePoints() {
            return this.buildChartPoints(this.revenueData);
        },
        expensePoints() {
            return this.buildChartPoints(this.expenseData);
        },
    },
    methods: {
        can(permission) {
            return this.isBoss || this.permissions[permission] === true;
        },
        setTab(tab) {
            this.tab = tab;
            this.loadTabData(tab);
        },
        async loadTabData(tab) {
            const ctx = { orgType: this.orgType, orgName: this.orgName };
            if (tab === 'dashboard') return this.refreshDashboard();
            if (tab === 'employees') {
                const employees = await callServer('openManagement', ctx);
                if (employees) this.employees = employees.employees;
            }
            if (tab === 'timeclock') {
                const status = await callServer('getTimeclockStatus', ctx);
                this.clockedIn = !!status;
                const hours = await callServer('getEmployeeHours', ctx);
                if (hours) this.myHours = hours;
                if (this.can('view_reports')) {
                    this.attendance = (await callServer('getAttendanceReport', ctx)) || {};
                }
            }
            if (tab === 'payroll') this.loadPayrollPreview();
            if (tab === 'finance') {
                this.finance = (await callServer('getFinanceOverview', ctx)) || { ledgers: {} };
                this.transactions = (await callServer('getTransactions', ctx)) || [];
            }
            if (tab === 'invoices') {
                this.invoices = (await callServer('getBusinessInvoices', ctx)) || [];
            }
            if (tab === 'inventory') {
                this.inventoryData = (await callServer('getInventoryOverview', ctx)) || { currentStock: [], lowStock: [], popular: [] };
                this.purchaseOrders = (await callServer('getPurchaseOrders', ctx)) || [];
            }
            if (tab === 'scheduling') {
                this.schedule = (await callServer('getSchedule', ctx)) || [];
                this.myShifts = (await callServer('getMyShifts', ctx)) || [];
                this.leaveRequests = (await callServer('getLeaveRequests', ctx)) || [];
            }
            if (tab === 'applications') {
                this.applications = (await callServer('getApplications', ctx)) || [];
            }
            if (tab === 'mystuff') {
                this.myInvoices = (await callServer('getMyInvoices')) || [];
                this.myShifts = (await callServer('getMyShifts', ctx)) || [];
            }
            if (tab === 'analytics') {
                const analytics = await callServer('getAnalytics', ctx);
                if (analytics) {
                    this.revenueData = analytics.revenue || [];
                    this.expenseData = analytics.expenses || [];
                }
            }
            if (tab === 'settings') {
                this.business = await callServer('getBusinessSettings', ctx);
                this.settingsForm = this.business ? {
                    label: this.business.label,
                    description: this.business.description,
                    color: this.business.color,
                    logoUrl: this.business.logo_url,
                    bannerUrl: this.business.banner_url,
                    openingHour: this.business.opening_hour,
                    closingHour: this.business.closing_hour,
                    taxPercent: this.business.tax_percent,
                    discordWebhook: this.business.discord_webhook,
                } : {};
                this.rankPermissions = (await callServer('getRankPermissions', ctx)) || [];
            }
        },
        async refreshDashboard() {
            const result = await callServer('openManagement', { orgType: this.orgType, orgName: this.orgName });
            if (!result) return;
            this.business = result.business;
            this.grade = result.grade;
            this.isBoss = result.isBoss;
            this.permissions = result.permissions;
            this.stats = result.stats;
            this.recentActivity = result.recentActivity;
            this.employees = result.employees;
        },
        async toggleClock() {
            const ctx = { orgType: this.orgType, orgName: this.orgName };
            const result = this.clockedIn ? await callServer('clockOut', ctx) : await callServer('clockIn', ctx);
            if (result && result.success) {
                this.clockedIn = !this.clockedIn;
                this.notify(result.message, 'success');
            } else if (result) {
                this.notify(result.message, 'error');
            }
        },

        // Employees
        async openHirePanel() {
            this.showHirePanel = !this.showHirePanel;
            if (this.showHirePanel) this.loadNearbyPlayers();
        },
        async loadNearbyPlayers() {
            this.nearbyPlayers = (await callServer('getNearbyPlayers')) || [];
        },
        async hireEmployee() {
            if (!this.hireTarget) return;
            const result = await callServer('hireEmployee', { orgType: this.orgType, orgName: this.orgName, targetId: this.hireTarget.id });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) {
                this.showHirePanel = false;
                this.refreshDashboard();
            }
        },
        async fireEmployee(e) {
            const result = await callServer('fireEmployee', { orgType: this.orgType, orgName: this.orgName, citizenid: e.citizenid });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.employees = this.employees.filter((emp) => emp.citizenid !== e.citizenid);
        },
        promptPromote(e) {
            const grade = prompt(`Promote ${e.name} to grade (0-${this.grade}):`, e.grade);
            if (grade === null) return;
            callServer('promoteEmployee', { orgType: this.orgType, orgName: this.orgName, citizenid: e.citizenid, grade: Number(grade) }).then((result) => {
                this.notify(result.message, result.success ? 'success' : 'error');
                if (result.success) this.refreshDashboard();
            });
        },

        // Profile
        async openProfile(citizenid) {
            const ctx = { orgType: this.orgType, orgName: this.orgName, citizenid };
            const profile = await callServer('getEmployeeProfile', ctx);
            if (!profile) return this.notify('Unable to load profile', 'error');
            this.profile = profile;
            this.profileTab = 'info';
        },
        async submitReview() {
            const result = await callServer('addReview', { orgType: this.orgType, orgName: this.orgName, citizenid: this.profile.citizenid, ...this.reviewForm });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.openProfile(this.profile.citizenid);
        },
        async submitNote() {
            if (!this.noteForm) return;
            const result = await callServer('addNote', { orgType: this.orgType, orgName: this.orgName, citizenid: this.profile.citizenid, note: this.noteForm });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.noteForm = ''; this.openProfile(this.profile.citizenid); }
        },
        async submitWarning() {
            if (!this.warningForm) return;
            const result = await callServer('addWarning', { orgType: this.orgType, orgName: this.orgName, citizenid: this.profile.citizenid, reason: this.warningForm });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.warningForm = ''; this.openProfile(this.profile.citizenid); }
        },
        async submitAchievement() {
            if (!this.achievementForm) return;
            const result = await callServer('awardAchievement', { orgType: this.orgType, orgName: this.orgName, citizenid: this.profile.citizenid, achievement: this.achievementForm });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.openProfile(this.profile.citizenid);
        },
        achievementLabel(key) {
            return ACHIEVEMENT_LABELS[key] || key;
        },

        // Payroll
        async loadPayrollPreview() {
            this.payrollPreview = (await callServer('getPayrollPreview', { orgType: this.orgType, orgName: this.orgName })) || [];
        },
        async runPayroll() {
            const result = await callServer('runPayroll', { orgType: this.orgType, orgName: this.orgName });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.loadPayrollPreview(); this.refreshDashboard(); }
        },

        // Finance
        ledgerLabel(name) {
            return name.split('_').map((w) => w[0].toUpperCase() + w.slice(1)).join(' ');
        },
        async depositFunds() {
            const result = await callServer('depositFunds', { orgType: this.orgType, orgName: this.orgName, ledgerName: this.moneyLedger, amount: Number(this.moneyAmount), reason: this.moneyReason });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.moneyAmount = 0; this.moneyReason = ''; this.loadTabData('finance'); }
        },
        async withdrawFunds() {
            const result = await callServer('withdrawFunds', { orgType: this.orgType, orgName: this.orgName, ledgerName: this.moneyLedger, amount: Number(this.moneyAmount), reason: this.moneyReason });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.moneyAmount = 0; this.moneyReason = ''; this.loadTabData('finance'); }
        },
        async transferLedger() {
            const result = await callServer('transferLedger', { orgType: this.orgType, orgName: this.orgName, fromLedger: this.transferFrom, toLedger: this.transferTo, amount: Number(this.transferAmount) });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.transferAmount = 0; this.loadTabData('finance'); }
        },

        // Invoices
        invoiceCountByStatus(status) {
            return this.invoices.filter((i) => i.status === status).length;
        },
        async sendInvoice() {
            const result = await callServer('sendBusinessInvoice', { orgType: this.orgType, orgName: this.orgName, ...this.invoiceForm, amount: Number(this.invoiceForm.amount) });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.invoiceForm = { citizenid: '', reason: '', amount: 0 }; this.loadTabData('invoices'); }
        },
        async cancelInvoice(inv) {
            const result = await callServer('cancelBusinessInvoice', { orgType: this.orgType, orgName: this.orgName, invoiceId: inv.id });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('invoices');
        },
        async payMyInvoice(inv) {
            const result = await callServer('payMyInvoice', { invoiceId: inv.id });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('mystuff');
        },
        async declineMyInvoice(inv) {
            const result = await callServer('declineMyInvoice', { invoiceId: inv.id });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('mystuff');
        },
        async requestShiftSwap() {
            if (!this.swapForm.shiftId || !this.swapForm.swapWithCitizenId) return;
            const result = await callServer('requestShiftSwap', { shiftId: this.swapForm.shiftId, swapWithCitizenId: this.swapForm.swapWithCitizenId });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.swapForm = { shiftId: null, swapWithCitizenId: '' }; this.loadTabData('mystuff'); }
        },
        async acceptShiftSwap() {
            if (!this.acceptSwapShiftId) return;
            const result = await callServer('acceptShiftSwap', { shiftId: this.acceptSwapShiftId });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.acceptSwapShiftId = ''; this.loadTabData('mystuff'); }
        },

        // Inventory
        openStash() {
            axios.post(`https://${resourceName()}/openStash`, {});
        },
        async requestPurchase() {
            const result = await callServer('requestPurchase', { orgType: this.orgType, orgName: this.orgName, ...this.purchaseForm, quantity: Number(this.purchaseForm.quantity) });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.purchaseForm = { itemName: '', quantity: 1 }; this.loadTabData('inventory'); }
        },
        async resolvePurchase(order, approve) {
            const result = await callServer('resolvePurchaseOrder', { orgType: this.orgType, orgName: this.orgName, orderId: order.id, approve });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('inventory');
        },

        // Scheduling
        async createShift() {
            const result = await callServer('createShift', {
                orgType: this.orgType, orgName: this.orgName, citizenid: this.shiftForm.citizenid,
                startsAt: new Date(this.shiftForm.startsAt).getTime(), endsAt: new Date(this.shiftForm.endsAt).getTime(),
            });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.shiftForm = { citizenid: '', startsAt: '', endsAt: '' }; this.loadTabData('scheduling'); }
        },
        async acceptShift(shift) {
            const result = await callServer('acceptShift', { shiftId: shift.id });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('scheduling');
        },
        async requestLeave() {
            const result = await callServer('requestLeave', {
                orgType: this.orgType, orgName: this.orgName, reason: this.leaveForm.reason,
                startsAt: new Date(this.leaveForm.startsAt).getTime(), endsAt: new Date(this.leaveForm.endsAt).getTime(),
            });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) { this.leaveForm = { startsAt: '', endsAt: '', reason: '' }; this.loadTabData('scheduling'); }
        },
        async resolveLeave(request, approve) {
            const result = await callServer('resolveLeaveRequest', { orgType: this.orgType, orgName: this.orgName, requestId: request.id, approve });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('scheduling');
        },

        // Applications
        async resolveApplication(app, status) {
            const result = await callServer('resolveApplication', { orgType: this.orgType, orgName: this.orgName, applicationId: app.id, status });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.loadTabData('applications');
        },

        // Settings
        async saveSettings() {
            const result = await callServer('updateBusinessSettings', { orgType: this.orgType, orgName: this.orgName, ...this.settingsForm });
            this.notify(result.message, result.success ? 'success' : 'error');
        },
        permLabel(key) {
            return PERMISSION_LABELS[key] || key;
        },
        async saveRank(rank) {
            await callServer('setRankPay', {
                orgType: this.orgType, orgName: this.orgName, grade: rank.grade,
                hourlyPay: rank.hourlyPay, bonusPercent: rank.bonusPercent, overtimePercent: rank.overtimePercent,
            });
            const result = await callServer('setRankPermissions', { orgType: this.orgType, orgName: this.orgName, grade: rank.grade, permissions: rank.permissions });
            this.notify(result.message, result.success ? 'success' : 'error');
        },
        async postAnnouncement() {
            if (!this.announcementForm) return;
            const result = await callServer('postAnnouncement', { orgType: this.orgType, orgName: this.orgName, message: this.announcementForm });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.announcementForm = '';
        },

        // Formatting helpers
        fmt(n) {
            return new Intl.NumberFormat().format(Math.round(Number(n) || 0));
        },
        fmtHours(seconds) {
            return Math.round(((seconds || 0) / 3600) * 100) / 100;
        },
        timeAgo(ms) {
            if (!ms) return '';
            const diff = Date.now() - ms;
            const mins = Math.floor(diff / 60000);
            if (mins < 1) return 'just now';
            if (mins < 60) return `${mins}m ago`;
            const hours = Math.floor(mins / 60);
            if (hours < 24) return `${hours}h ago`;
            return `${Math.floor(hours / 24)}d ago`;
        },
        formatDateTime(ms) {
            if (!ms) return '';
            const d = new Date(ms);
            return d.toLocaleString(undefined, { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' });
        },
        ratingStars(rating) {
            const r = Math.round(Number(rating) || 5);
            return '★'.repeat(r) + '☆'.repeat(5 - r);
        },
        buildChartPoints(rows) {
            if (!rows || rows.length < 2) return '';
            const values = rows.map((r) => Number(r.total) || 0);
            const max = Math.max(...values, 1);
            const stepX = 600 / (rows.length - 1);
            return rows.map((r, i) => `${(i * stepX).toFixed(1)},${(200 - (Number(r.total) / max) * 190).toFixed(1)}`).join(' ');
        },
        notify(message, type) {
            const id = Date.now() + Math.random();
            this.toasts.push({ id, message, type: type || 'info' });
            setTimeout(() => {
                this.toasts = this.toasts.filter((t) => t.id !== id);
            }, 3500);
        },

        close() {
            this.isOpen = false;
            this.profile = null;
            axios.post(`https://${resourceName()}/closeManagement`, {});
        },

        // Shared (player-pooled) accounts
        async loadMySharedAccounts() {
            this.mySharedAccounts = (await callServer('getMySharedAccounts')) || [];
        },
        openSharedAccountFromPicker(acc) {
            this.showSharedPicker = false;
            axios.post(`https://${resourceName()}/openSharedAccount`, { orgName: acc.orgName });
        },
        closeSharedPicker() {
            this.showSharedPicker = false;
            axios.post(`https://${resourceName()}/closeManagement`, {});
        },
        async createSharedAccount() {
            if (!this.newSharedLabel) return;
            const result = await callServer('createSharedAccount', { label: this.newSharedLabel, amount: Number(this.newSharedAmount) || 0 });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) {
                this.newSharedLabel = '';
                this.newSharedAmount = 0;
                this.loadMySharedAccounts();
            }
        },
        async deleteSharedAccount() {
            const result = await callServer('deleteSharedAccount', { orgName: this.orgName });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.close();
        },
        async inviteToSharedAccount() {
            if (!this.inviteCitizenId) return;
            const result = await callServer('inviteToSharedAccount', { orgName: this.orgName, citizenid: this.inviteCitizenId });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) {
                this.inviteCitizenId = '';
                this.showInvitePanel = false;
                this.refreshDashboard();
            }
        },
        async removeFromSharedAccount(member) {
            const result = await callServer('removeFromSharedAccount', { orgName: this.orgName, citizenid: member.citizenid });
            this.notify(result.message, result.success ? 'success' : 'error');
            if (result.success) this.employees = this.employees.filter((e) => e.citizenid !== member.citizenid);
        },
        promptSharedLimit(member) {
            const limit = prompt(`Daily spending limit for ${member.name} (0 = unlimited):`, '0');
            if (limit === null) return;
            callServer('setSharedMemberLimit', { orgName: this.orgName, citizenid: member.citizenid, spendingLimit: Number(limit) || 0 }).then((result) => {
                this.notify(result.message, result.success ? 'success' : 'error');
            });
        },
        handleMessage(event) {
            const { action } = event.data;
            if (action === 'open') {
                this.orgType = event.data.orgType;
                this.orgName = event.data.orgName;
                this.isOpen = true;
                this.tab = 'dashboard';
                this.refreshDashboard();
                if (this.orgType !== 'shared') {
                    callServer('getTimeclockStatus', { orgType: this.orgType, orgName: this.orgName }).then((status) => {
                        this.clockedIn = !!status;
                    });
                }
            } else if (action === 'close') {
                this.isOpen = false;
            } else if (action === 'announcement') {
                this.announcementPopup = event.data.data;
                setTimeout(() => { this.announcementPopup = null; }, 8000);
            } else if (action === 'openSharedPicker') {
                this.showSharedPicker = true;
                this.loadMySharedAccounts();
            }
        },
        handleKeydown(event) {
            if (event.key === 'Escape') {
                if (this.showSharedPicker) return this.closeSharedPicker();
                if (this.isOpen) return this.close();
            }
        },
    },
    mounted() {
        window.addEventListener('message', this.handleMessage);
        document.addEventListener('keydown', this.handleKeydown);
    },
    beforeUnmount() {
        window.removeEventListener('message', this.handleMessage);
        document.removeEventListener('keydown', this.handleKeydown);
    },
}).mount('#app');
