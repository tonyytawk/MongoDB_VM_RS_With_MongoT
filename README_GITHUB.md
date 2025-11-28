# MongoDB Enterprise 8.2 + mongot Search (Self-Managed)

![MongoDB](https://img.shields.io/badge/MongoDB-Enterprise-brightgreen)
![Search](https://img.shields.io/badge/Feature-Search%20Enabled-blue)
![ReplicaSet](https://img.shields.io/badge/Replica%20Set-3%20Nodes-orange)
![mongot](https://img.shields.io/badge/mongot-Search%20Node-purple)
![Status](https://img.shields.io/badge/Deployment-Working-success)

## Overview
This repository contains the validated configuration steps used to deploy:
- **3× mongod EC2 nodes (replica set)**
- **1× mongot Search node**
- **MongoDB Enterprise 8.2.x**
- **mongot 0.55.x**

Terraform handled installation & systemd setup.  
This README captures **only the manual steps required to enable Search**.

---

## 1. Initialize Replica Set (Security Disabled)
```bash
mongosh "mongodb://localhost:27017/admin?directConnection=true"
```

### Create admin user
```js
db.createUser({
  user: "admin",
  pwd: "Admin1234",
  roles: [ { role: "root", db: "admin" } ]
})
```

### Initiate replica set
```js
rs.initiate({
  _id: "rs0",
  members: [
    { _id: 0, host: "10.0.1.105:27017" },
    { _id: 1, host: "10.0.1.150:27017" },
    { _id: 2, host: "10.0.1.216:27017" }
  ]
})
```

---

## 2. Configure Keyfile Authentication
```bash
sudo mkdir -p /etc/mongo
echo "mysecretkey123" | sudo tee /etc/mongo/keyfile >/dev/null
sudo chmod 600 /etc/mongo/keyfile
sudo chown mongod:mongod /etc/mongo/keyfile
```

Copy to all RS nodes.

---

## 3. Enable Security + Search Integration
Update `/etc/mongod.conf` on **all 3 nodes**:

```yaml
setParameter:
  searchIndexManagementHostAndPort: "<mongot_ip_private_ip>:27028"
  mongotHost: "<mongot_ip_private_ip>:27028"
  skipAuthenticationToSearchIndexManagementServer: false
  useGrpcForSearch: true
```

Restart:
```bash
sudo systemctl restart mongod
```

---

## 4. Configure mongot Node

### passwordFile (NO NEWLINE)
```bash
echo -n "Test1234" | sudo tee /etc/mongot/passwordFile >/dev/null
sudo chmod 600 /etc/mongot/passwordFile
```

### Create mongotUser
```js
db.createUser({
  user: "mongotUser",
  pwd: "Test1234",
  roles: [ { role: "searchCoordinator", db: "admin" } ]
})
```

#### Fix the systemd unit ExecStart

sudo vi /etc/systemd/system/mongot.service

Make sure the [Service] section looks like this:

[Service]
User=mongot
Group=mongot
ExecStart=/opt/mongot/bin/mongot --config /etc/mongot.conf
Restart=always
LimitNOFILE=64000


### Final `/etc/mongot.conf`
```yaml
syncSource:
  replicaSet:
    hostAndPort: "10.0.1.105:27017"
    username: "mongotUser"
    passwordFile: "/etc/mongot/passwordFile"
    tls: false
server:
  grpc:
    address: "0.0.0.0:27028"
```

Restart:
```bash
sudo systemctl restart mongot
```

---

## 5. Validate Search

### Create index
```js
db.adminCommand({
  createSearchIndexes: "docs",
  indexes: [{ name: "default", definition: { mappings: { dynamic: true } } }]
})
```

### Run $search
```js
db.docs.aggregate([
  { $search: { text: { query: "hello", path: "text" } } }
])
```

---

## Status
✔ Replica set operational  
✔ mongot initial sync complete  
✔ GRPC connection established  
✔ Search fully functional  

---

## Author
**Tony Tawk** – MongoDB Advisory Solutions Architect
