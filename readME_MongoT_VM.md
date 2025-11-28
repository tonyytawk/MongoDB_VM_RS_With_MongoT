# README_MongoT_VM.md  
## Deploying MongoDB Community (mongod) + MongoDBSearch (mongot) on 4 EC2 VMs  
### Architecture: 3-node Replica Set + 1 Search Node (Community Edition via Tarball/Package)

## 1. Overview
This guide covers installation of:
- **3 MongoD nodes** (Replica Set)
- **1 MongoT Search/Vector Engine node**
on **EC2 RedHat/CentOS-compatible VMs**, based strictly on official MongoDB Community Edition documentation:
https://www.mongodb.com/docs/manual/administration/install-community/

## 2. EC2 Requirements
- 4 EC2 instances (t3.medium or higher)
- RHEL/CentOS/Rocky Linux
- Ports:
  - 27017 (MongoD)
  - 27027 (MongoT)
  - SSH 22

Ensure all nodes can resolve each other (DNS or /etc/hosts).

## 3. Install MongoDB Community (mongod)
### Add Repo
sudo tee /etc/yum.repos.d/mongodb-org-8.2.repo <<EOF
[mongodb-org-8.2]
name=MongoDB Repository
baseurl=https://repo.mongodb.org/yum/redhat/$releasever/mongodb-org/8.2/x86_64/
gpgcheck=1
enabled=1
gpgkey=https://pgp.mongodb.com/server-8.2.asc
EOF

### Install
sudo yum install -y mongodb-org

### Start
sudo systemctl enable --now mongod

## 4. Configure Replica Set
Edit /etc/mongod.conf:
replication:
  replSetName: "rs0"

net:
  bindIp: 0.0.0.0
  port: 27017

Restart:
sudo systemctl restart mongod

### Initiate RS (node1)
mongosh
rs.initiate({
 _id: "rs0",
 members: [
  { _id: 0, host: "node1:27017" },
  { _id: 1, host: "node2:27017" },
  { _id: 2, host: "node3:27017" }
 ]
})

### Create admin + search user
use admin
db.createUser({ user: "admin", pwd: "Admin123!", roles:["root"] })

db.createUser({
 user: "search-sync-source",
 pwd: "SearchPass123!",
 roles:[{ role:"readWrite", db:"admin" }]
})

## 5. Install MongoT Search Node (EC2-4)
### Download mongot tarball
cd /opt
wget https://downloads.mongodb.com/onprem-search/mongot-<version>.tgz
tar -xvf mongot-*.tgz
mv mongot-* mongot

mkdir -p /var/log/mongot /var/lib/mongot
chown -R mongod:mongod /var/log/mongot /var/lib/mongot /opt/mongot

## 6. Configure mongot
/etc/mongot.conf:
net:
  bindIp: 0.0.0.0
  port: 27027

source:
  mongodb:
    uri: "mongodb://search-sync-source:SearchPass123!@node1:27017,node2:27017,node3:27017/?replicaSet=rs0&authSource=admin"

search:
  enabled: true

vectorSearch:
  enabled: true

## 7. Systemd Service for mongot
/etc/systemd/system/mongot.service:
[Unit]
Description=MongoDB Search Node (mongot)
After=network.target

[Service]
User=mongod
Group=mongod
ExecStart=/opt/mongot/bin/mongot --config /etc/mongot.conf
Restart=always

[Install]
WantedBy=multi-user.target

Enable:
sudo systemctl daemon-reload
sudo systemctl enable --now mongot

## 8. Validation Tests
### Replica Set
mongosh -u admin -p Admin123! --authenticationDatabase admin
rs.status()

### Insert Test Data
use test
db.docs.insertOne({ text: "Hello Search" })

### Create Search Index
db.adminCommand({
 createSearchIndexes: "docs",
 indexes: [{ name:"default", definition:{ mappings:{ dynamic:true }}}]
})

### Text Search Test
db.docs.aggregate([
 { $search:{ index:"default", text:{ query:"Hello", path:"text" }}},
 { $project:{ text:1, score:{ $meta:"searchScore" }}}
])

### Vector Search Test (optional)
db.docs.aggregate([
 { $vectorSearch:{
     index:"vector_index",
     path:"embedding",
     queryVector:[0.1,0.2,0.3],
     numCandidates:200,
     limit:5
 }},
 { $project:{ text:1, score:{ $meta:"vectorSearchScore" }}}
])

## 9. Deployment Completed
You now have:
- 3-node MongoD replica set
- 1 mongot search/vector engine
- Validated Search & Vector Search

