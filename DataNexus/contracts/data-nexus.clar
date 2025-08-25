;; Data Nexus - Decentralized Database Management System
;; A comprehensive platform for decentralized data storage with access control and versioning

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_TABLE_NOT_FOUND (err u404))
(define-constant ERR_RECORD_NOT_FOUND (err u405))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_PERMISSION_DENIED (err u403))
(define-constant ERR_TABLE_EXISTS (err u406))
(define-constant ERR_QUOTA_EXCEEDED (err u402))
(define-constant MAX_RECORD_SIZE u1000)
(define-constant MAX_TABLE_NAME_LENGTH u50)
(define-constant DEFAULT_QUOTA u100)

;; Data structures
(define-map database-tables
  { table-id: uint }
  {
    name: (string-ascii 50),
    owner: principal,
    schema: (string-ascii 200),
    record-count: uint,
    created-at: uint,
    updated-at: uint,
    is-public: bool,
    encryption-enabled: bool
  }
)

(define-map table-records
  { table-id: uint, record-id: uint }
  {
    data: (buff 1000),
    created-by: principal,
    created-at: uint,
    updated-at: uint,
    version: uint,
    is-deleted: bool,
    hash-signature: (buff 32)
  }
)

(define-map access-permissions
  { table-id: uint, user: principal }
  {
    can-read: bool,
    can-write: bool,
    can-delete: bool,
    granted-by: principal,
    granted-at: uint,
    expires-at: (optional uint)
  }
)

(define-map user-quotas
  { user: principal }
  {
    tables-created: uint,
    records-created: uint,
    storage-used: uint,
    quota-limit: uint,
    premium-user: bool
  }
)

(define-map table-indexes
  { table-id: uint, index-key: (buff 32) }
  {
    record-ids: (list 50 uint),
    index-type: (string-ascii 20),
    created-at: uint
  }
)

(define-map data-backups
  { table-id: uint, backup-id: uint }
  {
    backup-hash: (buff 32),
    record-count: uint,
    created-at: uint,
    created-by: principal,
    description: (string-ascii 100)
  }
)

;; Data variables
(define-data-var next-table-id uint u1)
(define-data-var next-record-id uint u1)
(define-data-var next-backup-id uint u1)
(define-data-var total-tables uint u0)
(define-data-var total-records uint u0)
(define-data-var total-storage-used uint u0)

;; Helper functions
(define-private (validate-string-input (input (string-ascii 50)))
  (> (len input) u0)
)

(define-private (validate-table-id (table-id uint))
  (and (> table-id u0) (< table-id (var-get next-table-id)))
)

(define-private (has-table-permission (table-id uint) (user principal) (permission-type (string-ascii 10)))
  (let (
    (table (unwrap! (map-get? database-tables { table-id: table-id }) false))
    (permission (map-get? access-permissions { table-id: table-id, user: user }))
  )
    (if (is-eq user (get owner table))
      true
      (match permission
        some-perm
          (if (is-eq permission-type "read")
            (get can-read some-perm)
            (if (is-eq permission-type "write")
              (get can-write some-perm)
              (if (is-eq permission-type "delete")
                (get can-delete some-perm)
                false)))
        (get is-public table) ;; Default to table's public setting
      )
    )
  )
)

(define-private (calculate-data-hash (data (buff 1000)))
  ;; Simple hash calculation using built-in hash160
  (hash160 data)
)

(define-private (update-user-quota (user principal) (storage-delta int))
  (let ((quota (default-to 
    { tables-created: u0, records-created: u0, storage-used: u0, quota-limit: DEFAULT_QUOTA, premium-user: false }
    (map-get? user-quotas { user: user }))))
    
    (map-set user-quotas
      { user: user }
      (merge quota {
        records-created: (+ (get records-created quota) u1),
        storage-used: (if (> storage-delta 0) 
          (+ (get storage-used quota) (to-uint storage-delta))
          (- (get storage-used quota) (to-uint (- 0 storage-delta))))
      })
    )
  )
)

(define-private (is-within-quota (user principal) (additional-storage uint))
  (let ((quota (default-to 
    { tables-created: u0, records-created: u0, storage-used: u0, quota-limit: DEFAULT_QUOTA, premium-user: false }
    (map-get? user-quotas { user: user }))))
    
    (or (get premium-user quota)
        (<= (+ (get storage-used quota) additional-storage) (get quota-limit quota)))
  )
)

;; Public functions
(define-public (create-table (name (string-ascii 50))
                            (schema (string-ascii 200))
                            (is-public bool)
                            (encryption-enabled bool))
  (let ((table-id (var-get next-table-id)))
    (asserts! (validate-string-input name) ERR_INVALID_INPUT)
    (asserts! (> (len schema) u0) ERR_INVALID_INPUT)
    (asserts! (is-within-quota tx-sender u0) ERR_QUOTA_EXCEEDED)
    
    (map-set database-tables
      { table-id: table-id }
      {
        name: name,
        owner: tx-sender,
        schema: schema,
        record-count: u0,
        created-at: block-height,
        updated-at: block-height,
        is-public: is-public,
        encryption-enabled: encryption-enabled
      }
    )
    
    ;; Update user quota
    (let ((quota (default-to 
      { tables-created: u0, records-created: u0, storage-used: u0, quota-limit: DEFAULT_QUOTA, premium-user: false }
      (map-get? user-quotas { user: tx-sender }))))
      
      (map-set user-quotas
        { user: tx-sender }
        (merge quota { tables-created: (+ (get tables-created quota) u1) })
      )
    )
    
    (var-set next-table-id (+ table-id u1))
    (var-set total-tables (+ (var-get total-tables) u1))
    (ok table-id)
  )
)

(define-public (insert-record (table-id uint) (data (buff 1000)))
  (let (
    (table (unwrap! (map-get? database-tables { table-id: table-id }) ERR_TABLE_NOT_FOUND))
    (record-id (var-get next-record-id))
  )
    (asserts! (validate-table-id table-id) ERR_TABLE_NOT_FOUND)
    (asserts! (has-table-permission table-id tx-sender "write") ERR_PERMISSION_DENIED)
    (asserts! (<= (len data) MAX_RECORD_SIZE) ERR_INVALID_INPUT)
    (asserts! (is-within-quota tx-sender (len data)) ERR_QUOTA_EXCEEDED)
    
    (let ((data-hash (calculate-data-hash data)))
      (map-set table-records
        { table-id: table-id, record-id: record-id }
        {
          data: data,
          created-by: tx-sender,
          created-at: block-height,
          updated-at: block-height,
          version: u1,
          is-deleted: false,
          hash-signature: data-hash
        }
      )
      
      ;; Update table record count
      (map-set database-tables
        { table-id: table-id }
        (merge table {
          record-count: (+ (get record-count table) u1),
          updated-at: block-height
        })
      )
      
      ;; Update quotas and global stats
      (update-user-quota tx-sender (to-int (len data)))
      (var-set next-record-id (+ record-id u1))
      (var-set total-records (+ (var-get total-records) u1))
      (var-set total-storage-used (+ (var-get total-storage-used) (len data)))
      
      (ok record-id)
    )
  )
)

(define-public (update-record (table-id uint) (record-id uint) (new-data (buff 1000)))
  (let (
    (table (unwrap! (map-get? database-tables { table-id: table-id }) ERR_TABLE_NOT_FOUND))
    (record (unwrap! (map-get? table-records { table-id: table-id, record-id: record-id }) ERR_RECORD_NOT_FOUND))
  )
    (asserts! (validate-table-id table-id) ERR_TABLE_NOT_FOUND)
    (asserts! (has-table-permission table-id tx-sender "write") ERR_PERMISSION_DENIED)
    (asserts! (not (get is-deleted record)) ERR_RECORD_NOT_FOUND)
    (asserts! (<= (len new-data) MAX_RECORD_SIZE) ERR_INVALID_INPUT)
    
    (let (
      (old-size (len (get data record)))
      (new-size (len new-data))
      (size-delta (- (to-int new-size) (to-int old-size)))
      (new-hash (calculate-data-hash new-data))
    )
      (asserts! (is-within-quota tx-sender (if (> size-delta 0) (to-uint size-delta) u0)) ERR_QUOTA_EXCEEDED)
      
      (map-set table-records
        { table-id: table-id, record-id: record-id }
        (merge record {
          data: new-data,
          updated-at: block-height,
          version: (+ (get version record) u1),
          hash-signature: new-hash
        })
      )
      
      ;; Update table timestamp
      (map-set database-tables
        { table-id: table-id }
        (merge table { updated-at: block-height })
      )
      
      ;; Update storage tracking
      (update-user-quota tx-sender size-delta)
      (var-set total-storage-used 
        (if (> size-delta 0)
          (+ (var-get total-storage-used) (to-uint size-delta))
          (- (var-get total-storage-used) (to-uint (- 0 size-delta)))))
      
      (ok (get version record))
    )
  )
)

(define-public (delete-record (table-id uint) (record-id uint))
  (let (
    (table (unwrap! (map-get? database-tables { table-id: table-id }) ERR_TABLE_NOT_FOUND))
    (record (unwrap! (map-get? table-records { table-id: table-id, record-id: record-id }) ERR_RECORD_NOT_FOUND))
  )
    (asserts! (validate-table-id table-id) ERR_TABLE_NOT_FOUND)
    (asserts! (has-table-permission table-id tx-sender "delete") ERR_PERMISSION_DENIED)
    (asserts! (not (get is-deleted record)) ERR_RECORD_NOT_FOUND)
    
    (map-set table-records
      { table-id: table-id, record-id: record-id }
      (merge record {
        is-deleted: true,
        updated-at: block-height
      })
    )
    
    ;; Update table record count and timestamp
    (map-set database-tables
      { table-id: table-id }
      (merge table {
        record-count: (- (get record-count table) u1),
        updated-at: block-height
      })
    )
    
    ;; Update storage tracking
    (let ((freed-space (len (get data record))))
      (update-user-quota tx-sender (- 0 (to-int freed-space)))
      (var-set total-storage-used (- (var-get total-storage-used) freed-space))
    )
    
    (ok true)
  )
)

(define-public (grant-table-access (table-id uint)
                                  (user principal)
                                  (can-read bool)
                                  (can-write bool)
                                  (can-delete bool)
                                  (expires-blocks (optional uint)))
  (let ((table (unwrap! (map-get? database-tables { table-id: table-id }) ERR_TABLE_NOT_FOUND)))
    (asserts! (validate-table-id table-id) ERR_TABLE_NOT_FOUND)
    (asserts! (is-eq tx-sender (get owner table)) ERR_UNAUTHORIZED)
    
    (let ((expiry-block 
      (match expires-blocks
        some-blocks (some (+ block-height some-blocks))
        none)))
      
      (map-set access-permissions
        { table-id: table-id, user: user }
        {
          can-read: can-read,
          can-write: can-write,
          can-delete: can-delete,
          granted-by: tx-sender,
          granted-at: block-height,
          expires-at: expiry-block
        }
      )
      (ok true)
    )
  )
)

(define-public (create-table-backup (table-id uint) (description (string-ascii 100)))
  (let (
    (table (unwrap! (map-get? database-tables { table-id: table-id }) ERR_TABLE_NOT_FOUND))
    (backup-id (var-get next-backup-id))
  )
    (asserts! (validate-table-id table-id) ERR_TABLE_NOT_FOUND)
    (asserts! (is-eq tx-sender (get owner table)) ERR_UNAUTHORIZED)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    
    ;; Create backup record (simplified - in production would include actual backup logic)
    (let ((backup-hash (hash160 0x1234567890abcdef))) ;; Simple static hash for demo
      (map-set data-backups
        { table-id: table-id, backup-id: backup-id }
        {
          backup-hash: backup-hash,
          record-count: (get record-count table),
          created-at: block-height,
          created-by: tx-sender,
          description: description
        }
      )
      
      (var-set next-backup-id (+ backup-id u1))
      (ok backup-id)
    )
  )
)

;; Read-only functions
(define-read-only (get-table (table-id uint))
  (map-get? database-tables { table-id: table-id })
)

(define-read-only (get-record (table-id uint) (record-id uint))
  (let ((record (map-get? table-records { table-id: table-id, record-id: record-id })))
    (match record
      some-record
        (if (has-table-permission table-id tx-sender "read")
          (some some-record)
          none)
      none
    )
  )
)

(define-read-only (get-user-quota (user principal))
  (map-get? user-quotas { user: user })
)

(define-read-only (get-table-permissions (table-id uint) (user principal))
  (map-get? access-permissions { table-id: table-id, user: user })
)

(define-read-only (query-records-by-table (table-id uint))
  (let ((table (map-get? database-tables { table-id: table-id })))
    (match table
      some-table
        (if (has-table-permission table-id tx-sender "read")
          (ok {
            table-info: (some some-table),
            can-access: true,
            record-count: (get record-count some-table)
          })
          (ok { 
            table-info: none, 
            can-access: false, 
            record-count: u0 
          })
        )
      (err ERR_TABLE_NOT_FOUND)
    )
  )
)

(define-read-only (get-platform-stats)
  (ok {
    total-tables: (var-get total-tables),
    total-records: (var-get total-records),
    total-storage-used: (var-get total-storage-used),
    next-table-id: (var-get next-table-id),
    next-record-id: (var-get next-record-id)
  })
)