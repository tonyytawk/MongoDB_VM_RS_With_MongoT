# MongoDB 8.2 Replica Set + mongot Search on AWS (Terraform)

This project uses Terraform to provision a small AWS environment for a self‑managed MongoDB 8.2 replica set (3× `mongod`) plus one `mongot` search node.

It is intended as a **POC/demo** and **not** as a production‑hardened deployment.

---

## 1. What Terraform Deploys

Running this Terraform will create the following in your AWS account:

- **Networking**
  - 1 VPC with CIDR `10.0.0.0/16`.
  - 1 public subnet `10.0.1.0/24` in a single AZ (`var.aws_az`, default `me-south-1a`).
  - 1 Internet Gateway attached to the VPC.
  - 1 route table with a default route `0.0.0.0/0` via the Internet Gateway, associated to the subnet.

- **Security**
  - 1 security group `mongo-mongot-sg` that:
    - Allows SSH (`tcp/22`) from `var.ssh_allowed_cidrs` (default `0.0.0.0/0`).
    - Allows MongoDB (`tcp/27017`) from the same CIDRs.
    - Allows mongot gRPC ports (`tcp/27027`, `tcp/27028`) from inside the VPC CIDR (`10.0.0.0/16`).

- **Key pair**
  - 1 AWS key pair resource whose public key is read from your local file (`var.ssh_public_key_path`).

- **Compute**
  - **3× EC2 instances** (`aws_instance.mongod_nodes`) for the MongoDB replica set:
    - Instance type: `var.ec2_instance_type` (default `t3.xlarge`).
    - AMI: `var.ec2_ami_id` (you must supply a valid Linux AMI ID in `terraform.tfvars`).
    - Each instance is in the public subnet with a public IP and the `mongo-mongot-sg` security group.
    - Cloud‑init/user data script: `user_data_mongod.sh.tftpl` (installs/configures `mongod`).
  - **1× EC2 instance** (`aws_instance.mongot_node`) for the mongot search node:
    - Same instance type and AMI variables as above.
    - In the same subnet and security group, with a public IP.
    - Cloud‑init/user data script: `user_data_mongot.sh.tftpl` (installs/configures `mongot`).

- **Outputs** (after `terraform apply`)
  - `mongod_public_ips` – public IPs of the 3 mongod instances.
  - `mongod_private_ips` – private IPs of the 3 mongod instances.
  - `mongot_public_ip` – public IP of the mongot instance.

> **Note:** The user‑data scripts assume a RHEL/CentOS/Rocky/Amazon‑Linux‑compatible AMI that supports cloud‑init and standard `yum`/`systemctl` tooling.

---

## 2. Prerequisites

Before you run Terraform, you need:

- **Local tooling**
  - [Terraform](https://developer.hashicorp.com/terraform/downloads) `>= 1.3.0`.
  - AWS CLI (optional but recommended for troubleshooting).

- **AWS account & credentials**
  - An AWS account with permissions to create:
    - VPC, subnet, Internet Gateway, route table/association.
    - Security groups.
    - EC2 instances.
    - Key pairs.
  - Credentials exported in your environment in a way Terraform/AWS provider can use (e.g. `AWS_PROFILE`, `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY`, or SSO profile).

- **SSH keypair**
  - An existing SSH keypair on your local machine.
  - The **public** key file path will be used by Terraform to create the AWS key pair.

- **AMI**
  - A valid AMI ID for a RHEL/CentOS/Rocky or Amazon Linux family OS in the target region (`me-south-1` by default).
  - This AMI must support EC2 user‑data/cloud‑init for the bootstrap scripts to run.

---

## 3. Configuration

1. Copy the example variables file:

   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

2. Edit `terraform.tfvars` and set at least:

   - `aws_region` – e.g. `"me-south-1"`.
   - `aws_az` – e.g. `"me-south-1a"`.
   - `ec2_ami_id` – replace `"ami-xxxxxxxx"` with a real AMI ID.
   - `ssh_key_name` – logical name for the AWS key pair (e.g. `"mongot-key"`).
   - `ssh_public_key_path` – path to your local **public** key file, e.g. `"~/.ssh/id_rsa.pub"`.
   - Optionally adjust:
     - `ssh_allowed_cidrs` (lock down SSH/MongoDB to your IP range).
     - `mongo_admin_user`, `mongo_admin_password`.
     - `mongo_search_user`, `mongo_search_password`.

3. (Optional) Review the bootstrap scripts to understand what is installed:

   - `user_data_mongod.sh.tftpl` – installs MongoDB, configures replica set, systemd service, etc.
   - `user_data_mongot.sh.tftpl` – installs mongot, configures syncSource, systemd service, etc.

---

## 4. Running Terraform

From this directory:

```bash
terraform init
terraform plan
terraform apply
```

After `apply` completes successfully, Terraform will print the output values, including:

- `mongod_public_ips`
- `mongod_private_ips`
- `mongot_public_ip`

You can use these to SSH into the instances using the SSH key you configured.

Example SSH to a mongod node:

```bash
ssh -i "$HOME/.ssh/<your_private_key>" ec2-user@<one_of_mongod_public_ips>
```

Example SSH to the mongot node:

```bash
ssh -i "$HOME/.ssh/<your_private_key>" ec2-user@$(terraform output -raw mongot_public_ip)
```

(Replace `ec2-user` with the correct username for your chosen AMI.)

---

## 5. What You Get After Terraform

Once Terraform has created the resources, you will have:

- **Infrastructure**
  - 1 VPC + public subnet + IGW + routing for outbound Internet access.
  - 1 security group exposing SSH and MongoDB/mongot ports as described above.

- **Compute**
  - **3 MongoDB (mongod) EC2 instances** forming a replica set (`rs0` by default).
  - **1 mongot EC2 instance** acting as the search node.

The bootstrap scripts are responsible for installing binaries, configuring `mongod` and `mongot`, and registering systemd services. Depending on your AMI and any further tweaks, you may still need to perform some **manual configuration steps** to finalize the deployment.

---

## 6. Manual Steps (from `README_GITHUB.md`)

The file `README_GITHUB.md` in this repository contains the validated **manual steps** used in a working deployment. You should follow those steps after Terraform has created the 3 mongod and 1 mongot instances.

At a high level, `README_GITHUB.md` covers:

1. **Initialize the replica set and create the admin user**
   - Connect with `mongosh` to one mongod node.
   - Create the `admin` user with `root` role in the `admin` database.
   - Run `rs.initiate(...)` with the private IPs of the 3 mongod nodes to form the replica set.

2. **Configure keyfile authentication**
   - Create a keyfile (e.g. under `/etc/mongo/keyfile`) with restrictive permissions.
   - Copy the same keyfile to all 3 replica‑set nodes.
   - Update `mongod.conf` as required and restart `mongod` so that keyfile auth is enforced.

3. **Enable security + search integration on mongod**
   - On each mongod node, update `/etc/mongod.conf` to set:
     - `searchIndexManagementHostAndPort: "<mongot_private_ip>:27028"`
     - `mongotHost: "<mongot_private_ip>:27028"`
     - `skipAuthenticationToSearchIndexManagementServer: false`
     - `useGrpcForSearch: true`
   - Restart `mongod` on all 3 nodes.

4. **Configure the mongot node**
   - Create `/etc/mongot/passwordFile` (no newline) with the password used for the `mongotUser`.
   - In `mongosh`, create `mongotUser` with the `searchCoordinator` role on `admin`.
   - Ensure the `mongot` systemd unit runs as user/group `mongot` and that `ExecStart` points to the correct binary and config file.
   - Adjust `/etc/mongot.conf` to point to the primary mongod node (`hostAndPort` using its private IP and the correct credentials).
   - Restart the `mongot` service.

5. **Validate Search**
   - Create a collection and insert test data.
   - Use `createSearchIndexes` to create a search index.
   - Run an aggregation pipeline with `$search` to confirm results are returned.

> For the exact commands, concrete IP addresses, and example configs, **refer directly to `README_GITHUB.md`** in this repository.

---

## 7. Repository Notes

- Do **not** commit real secrets (passwords, private keys, keyfiles) to Git.
- The provided `terraform.tfvars.example` is a template; create your own `terraform.tfvars` and keep it out of version control (add it to `.gitignore`).
- `README_GITHUB.md` documents one known‑good manual configuration flow; this `README.md` focuses on Terraform usage and how it fits into that flow.
