# Data Nexus

A decentralized database management system built with Clarity smart contracts that provides secure, permissioned data storage with versioning, access control, and quota management for blockchain applications.

## Overview

Data Nexus eliminates the need for centralized databases in blockchain applications by providing a comprehensive on-chain data management solution. It enables developers to store, query, and manage structured data with enterprise-grade features like access control, versioning, and backup systems.

## Features

- **Decentralized Storage**: Store structured data on-chain with custom schemas
- **Granular Access Control**: Read, write, and delete permissions per user per table
- **Data Versioning**: Automatic version tracking for all record modifications
- **Quota Management**: Prevent abuse with configurable storage limits
- **Soft Deletes**: Maintain data integrity while marking records as deleted
- **Table Indexing**: Efficient data retrieval with custom indexes
- **Backup System**: Create immutable snapshots of table data
- **Encryption Support**: Optional encryption flag for sensitive data
- **Public/Private Tables**: Control table visibility and default access

## Quick Start

### Create a Data Table
```clarity
;; Create a user profile table with schema
(contract-call? .data-nexus create-table
  "user-profiles"                    ;; table name
  "id:uint,name:string,email:string" ;; schema definition
  false                              ;; private table
  true)                              ;; encryption enabled
```

### Insert Record
```clarity
;; Add a user profile record
(contract-call? .data-nexus insert-record
  u1  ;; table ID
  0x7b226964223a312c226e616d65223a22416c696365222c22656d61696c223a22616c69636540656d61696c2e636f6d227d) ;; JSON data as buffer
```

### Update Existing Record
```clarity
;; Update user profile with version tracking
(contract-call? .data-nexus update-record
  u1 u1  ;; table ID, record ID
  0x7b226964223a312c226e616d65223a22416c69636520536d697468222c22656d61696c223a22616c69636540656d61696c2e636f6d227d)
```

### Grant Table Access
```clarity
;; Give another user read and write permissions
(contract-call? .data-nexus grant-table-access
  u1              ;; table ID
  'SP-USER-ADDR   ;; user to grant access
  true            ;; can read
  true            ;; can write  
  false           ;; cannot delete
  (some u4320))   ;; expires in 30 days
```

## Core Functions

| Function | Access | Description |
|----------|--------|-------------|
| `create-table` | Public | Create new data table with schema |
| `insert-record` | Table Writers | Add new records with versioning |
| `update-record` | Table Writers | Modify existing records |
| `delete-record` | Table Deleters | Soft delete records |
| `grant-table-access` | Table Owner | Manage user permissions |
| `create-table-backup` | Table Owner | Create immutable backups |

## Data Schema Examples

### User Profiles
```clarity
;; Schema: "id:uint,username:string,email:string,created:uint"
(contract-call? .data-nexus create-table
  "users" "id:uint,username:string,email:string,created:uint" false false)
```

### Product Inventory
```clarity
;; Schema: "sku:string,name:string,price:uint,quantity:uint,category:string"
(contract-call? .data-nexus create-table
  "products" "sku:string,name:string,price:uint,quantity:uint,category:string" true false)
```

### Transaction History
```clarity
;; Schema: "tx_id:string,from:principal,to:principal,amount:uint,timestamp:uint"
(contract-call? .data-nexus create-table
  "transactions" "tx_id:string,from:principal,to:principal,amount:uint,timestamp:uint" false true)
```

## Use Cases

### DeFi Analytics Platform
```clarity
;; Store trading data with access control
(define-public (create-trading-table)
  (contract-call? .data-nexus create-table
    "trades" "trader:principal,token:string,amount:uint,price:uint,timestamp:uint" false false))

(define-public (log-trade (trader principal) (token (string-ascii 10)) (amount uint) (price uint))
  (let ((trade-data (encode-trade-json trader token amount price)))
    (contract-call? .data-nexus insert-record u1 trade-data)))
```

### Supply Chain Tracking
```clarity
;; Track product provenance
(define-public (create-supply-chain)
  (contract-call? .data-nexus create-table
    "supply-chain" "product_id:string,location:string,timestamp:uint,verified:bool" true false))

(define-public (track-shipment (product-id (string-ascii 20)) (location (string-ascii 50)))
  (contract-call? .data-nexus insert-record u2 (encode-shipment product-id location)))
```

### Gaming Leaderboards
```clarity
;; Store player scores and achievements
(define-public (create-leaderboard)
  (contract-call? .data-nexus create-table
    "scores" "player:principal,game:string,score:uint,level:uint,timestamp:uint" true false))

(define-public (submit-score (game (string-ascii 20)) (score uint) (level uint))
  (contract-call? .data-nexus insert-record u3 (encode-score tx-sender game score level)))
```

### Identity Management
```clarity
;; Decentralized user profiles
(define-public (create-identity-system)
  (contract-call? .data-nexus create-table
    "identities" "user:principal,name:string,bio:string,verified:bool" false true))

(define-public (update-profile (name (string-ascii 50)) (bio (string-ascii 200)))
  (let ((profile-data (encode-profile tx-sender name bio)))
    (contract-call? .data-nexus insert-record u4 profile-data)))
```

## Access Control Levels

### Permission Types
- **Read Access**: Query table data and schema
- **Write Access**: Insert and update records
- **Delete Access**: Soft delete records
- **Owner Access**: Full control including granting permissions

### Permission Examples
```clarity
;; Read-only access for analytics
(contract-call? .data-nexus grant-table-access table-id analyst true false false (some u8640))

;; Full access for admin
(contract-call? .data-nexus grant-table-access table-id admin true true true none)

;; Temporary write access
(contract-call? .data-nexus grant-table-access table-id contributor true true false (some u2160))
```

## Data Integrity Features

### Version Tracking
- Every record update increments version number
- Original creation timestamp preserved
- Update timestamps tracked automatically
- Hash signatures ensure data authenticity

### Soft Delete System
- Records marked as deleted rather than destroyed
- Maintains referential integrity
- Allows data recovery if needed
- Frees storage quota when deleted

### Backup System
```clarity
;; Create table backup
(contract-call? .data-nexus create-table-backup u1 "Monthly backup - Q4 2024")

;; Query backup info
(contract-call? .data-nexus get-table-backup u1 u1)
```

## Quota Management

### Storage Limits
- **Default Quota**: 100 storage units per user
- **Premium Users**: Unlimited storage
- **Dynamic Tracking**: Real-time storage usage monitoring
- **Quota Enforcement**: Prevents spam and abuse

### Quota Monitoring
```clarity
;; Check user's current quota usage
(contract-call? .data-nexus get-user-quota 'SP-USER-ADDRESS)

;; Returns: {tables-created, records-created, storage-used, quota-limit, premium-user}
```

## Security Features

- **Permission Validation**: All operations check user permissions
- **Data Hashing**: Records include hash signatures for integrity
- **Access Expiration**: Time-limited permissions automatically expire
- **Owner Controls**: Table creators maintain full administrative control
- **Soft Delete Protection**: Deleted data remains for audit trails

## Error Codes

- `u401` - Unauthorized access
- `u404` - Table not found
- `u405` - Record not found
- `u400` - Invalid input data
- `u403` - Permission denied
- `u406` - Table already exists
- `u402` - Quota exceeded

## Integration Examples

### React Frontend Integration
```javascript
// Query table data
const tableData = await contractCall({
  contractAddress: 'SP...',
  contractName: 'data-nexus',
  functionName: 'query-records-by-table',
  functionArgs: [uintCV(1)]
});
```

### DApp Backend Integration
```clarity
(define-public (get-user-dashboard (user principal))
  (let (
    (user-tables (filter-user-tables user))
    (recent-records (get-recent-user-records user))
  )
    (ok {tables: user-tables, records: recent-records})))
```

## Best Practices

### Schema Design
- Keep schemas simple and well-defined
- Use consistent field naming conventions
- Consider data size limits (1KB per record)
- Plan for future schema evolution

### Access Control
- Follow principle of least privilege
- Use time-limited permissions when possible
- Regularly audit table permissions
- Separate read and write access appropriately

### Data Management
- Implement proper backup strategies
- Monitor quota usage regularly
- Use soft deletes for important data
- Maintain data integrity with validation

## Performance Considerations

- **Record Size**: Maximum 1KB per record for optimal performance
- **Batch Operations**: Consider batch inserts for large datasets
- **Indexing**: Use table indexes for frequently queried data
- **Quota Monitoring**: Regular cleanup of unused data

## Contributing

This project welcomes contributions for:
- Additional indexing strategies
- Enhanced query capabilities
- Improved storage optimization
- Advanced encryption features
- Cross-table relationship support