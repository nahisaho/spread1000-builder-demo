// ============================================================
// Module: Azure Budget
// ============================================================

@description('Resource name prefix')
param prefix string

@description('Budget limit in JPY')
param budgetLimitJpy int

@description('Notification email')
param ownerEmail string

// --- Budget ---
resource budget 'Microsoft.Consumption/budgets@2023-11-01' = {
  name: 'budget-${prefix}'
  properties: {
    timePeriod: {
      startDate: '2026-07-01'
      endDate: '2027-01-31'
    }
    timeGrain: 'Monthly'
    amount: budgetLimitJpy
    category: 'Cost'
    notifications: {
      notify70pct: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 70
        contactEmails: [ownerEmail]
        thresholdType: 'Actual'
      }
      notify90pct: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 90
        contactEmails: [ownerEmail]
        thresholdType: 'Actual'
      }
      forecast100pct: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 100
        contactEmails: [ownerEmail]
        thresholdType: 'Forecasted'
      }
    }
  }
}
