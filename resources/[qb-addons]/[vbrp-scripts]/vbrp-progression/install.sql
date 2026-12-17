-- vbrp-progression tables (also created automatically on resource start)
CREATE TABLE IF NOT EXISTS vbrp_referral_codes (
  citizenid VARCHAR(50) NOT NULL, code VARCHAR(16) NOT NULL, created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (citizenid), UNIQUE KEY uq_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_referrals (
  id INT NOT NULL AUTO_INCREMENT, referrer_cid VARCHAR(50) NOT NULL, referred_cid VARCHAR(50) NOT NULL, code VARCHAR(16) NOT NULL,
  status VARCHAR(16) NOT NULL DEFAULT 'pending', stage INT NOT NULL DEFAULT 0, coins_paid INT NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, rewarded_at TIMESTAMP NULL DEFAULT NULL,
  revoked_at TIMESTAMP NULL DEFAULT NULL, revoked_by VARCHAR(64) NULL DEFAULT NULL,
  PRIMARY KEY (id), UNIQUE KEY uq_referred (referred_cid), KEY idx_referrer (referrer_cid), KEY idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_level_claims (
  citizenid VARCHAR(50) NOT NULL, track VARCHAR(32) NOT NULL, level INT NOT NULL, claimed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (citizenid, track, level)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_prog_profile (
  citizenid VARCHAR(50) NOT NULL, first_seen BIGINT NOT NULL DEFAULT 0, legacy TINYINT NOT NULL DEFAULT 0,
  active_title VARCHAR(48) NULL DEFAULT NULL, welcome_given TINYINT NOT NULL DEFAULT 0, PRIMARY KEY (citizenid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_prog_titles (
  citizenid VARCHAR(50) NOT NULL, title VARCHAR(48) NOT NULL, source VARCHAR(64) NULL DEFAULT NULL,
  unlocked_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (citizenid, title)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_prog_perks (
  id INT NOT NULL AUTO_INCREMENT, citizenid VARCHAR(50) NOT NULL, kind VARCHAR(24) NOT NULL, data TEXT NULL,
  uses INT NOT NULL DEFAULT 1, expires_at BIGINT NULL DEFAULT NULL, source VARCHAR(64) NULL DEFAULT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (id), KEY idx_cid (citizenid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_prog_fp (
  citizenid VARCHAR(50) NOT NULL, lic_h VARCHAR(64) NULL DEFAULT NULL, ip_h VARCHAR(64) NULL DEFAULT NULL, ids_h TEXT NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (citizenid), KEY idx_lic (lic_h), KEY idx_ip (ip_h)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
CREATE TABLE IF NOT EXISTS vbrp_prog_meta (
  k VARCHAR(48) NOT NULL, v TEXT NULL, PRIMARY KEY (k)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
-- NOTE: on first start the resource marks every existing character as 'legacy' (cannot redeem referral codes).