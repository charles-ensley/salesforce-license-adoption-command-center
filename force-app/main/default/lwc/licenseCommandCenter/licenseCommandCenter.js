import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getMetrics from '@salesforce/apex/LicenseCommandCenterController.getMetrics';

export default class LicenseCommandCenter extends LightningElement {
    metrics;
    error;
    isLoading = true;
    _wired;

    @wire(getMetrics)
    wiredMetrics(result) {
        this._wired = result;
        if (result.data) {
            this.metrics = result.data;
            this.error = undefined;
            this.isLoading = false;
        } else if (result.error) {
            this.error = result.error;
            this.metrics = undefined;
            this.isLoading = false;
        }
    }

    get hasData() {
        return this.metrics && !this.error;
    }

    get generatedAtLabel() {
        if (!this.metrics || !this.metrics.generatedAt) {
            return '';
        }
        const d = new Date(this.metrics.generatedAt);
        return d.toLocaleString();
    }

    get reclamationLabel() {
        const n = this.metrics ? this.metrics.staleUsers : 0;
        return `Up to ${n} Salesforce seat${n === 1 ? '' : 's'} may be reclaimable`;
    }

    get kpis() {
        const m = this.metrics;
        if (!m) {
            return [];
        }
        return [
            {
                key: 'util',
                label: 'Salesforce License Utilization',
                value: `${m.sfLicenseUtilization}%`,
                sub: `${m.sfLicenseUsed} of ${m.sfLicenseTotal} seats used`,
                accentClass: this.accent(m.sfLicenseUtilization >= 90 ? 'danger' : m.sfLicenseUtilization >= 75 ? 'warning' : 'success'),
                icon: 'utility:resource_capacity'
            },
            {
                key: 'avail',
                label: 'Available Seats',
                value: `${m.sfLicenseAvailable}`,
                sub: 'Ready to assign',
                accentClass: this.accent('neutral'),
                icon: 'utility:add'
            },
            {
                key: 'stale',
                label: 'Stale / Never Logged In',
                value: `${m.staleUsers}`,
                sub: `${m.neverLoggedIn} never logged in`,
                accentClass: this.accent('danger'),
                icon: 'utility:clock'
            },
            {
                key: 'mau',
                label: 'Monthly Active Users',
                value: `${m.mau30}`,
                sub: 'Unique logins, last 30 days',
                accentClass: this.accent('success'),
                icon: 'utility:success'
            },
            {
                key: 'readonly',
                label: 'Read-Only Candidates',
                value: `${m.readOnlyCandidates}`,
                sub: 'Logged in, created nothing',
                accentClass: this.accent('warning'),
                icon: 'utility:preview'
            },
            {
                key: 'frozen',
                label: 'Frozen Users',
                value: `${m.frozenUsers}`,
                sub: 'Still consuming a seat',
                accentClass: this.accent(m.frozenUsers > 0 ? 'danger' : 'neutral'),
                icon: 'utility:freeze_row'
            }
        ];
    }

    get trend() {
        const t = (this.metrics && this.metrics.mauTrend) || [];
        const max = Math.max(1, ...t.map((x) => x.value));
        return t.map((x) => ({
            key: x.label,
            label: x.label,
            value: x.value,
            style: `height:${Math.max(4, Math.round((x.value / max) * 100))}%`
        }));
    }

    get hasTrend() {
        return this.trend.length > 0;
    }

    get addOns() {
        const a = (this.metrics && this.metrics.topAddOnLicenses) || [];
        const max = Math.max(1, ...a.map((x) => x.value));
        return a.map((x) => ({
            key: x.label,
            label: x.label,
            value: x.value,
            style: `width:${Math.max(3, Math.round((x.value / max) * 100))}%`
        }));
    }

    get hasAddOns() {
        return this.addOns.length > 0;
    }

    get links() {
        const l = (this.metrics && this.metrics.links) || [];
        return l.map((item) => ({
            key: item.id,
            label: item.label,
            url: `/lightning/r/${item.type}/${item.id}/view`,
            iconName: item.type === 'Dashboard' ? 'utility:dashboard' : 'utility:table'
        }));
    }

    get hasLinks() {
        return this.links.length > 0;
    }

    accent(tone) {
        return `kpi-value kpi-${tone}`;
    }

    handleRefresh() {
        this.isLoading = true;
        refreshApex(this._wired).finally(() => {
            this.isLoading = false;
        });
    }
}
