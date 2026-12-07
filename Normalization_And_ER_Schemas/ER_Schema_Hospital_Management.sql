-- Topic: ER-to-Relational Mapping — Hospital Management System
-- Concepts: Strong and Weak Entities, Multivalued Attributes, 1:N and M:N Mapping,
--           ALTER, Multi-Table UPDATE, Upsert Summary, Cascade DELETE, Analytics

CREATE DATABASE IF NOT EXISTS uni_mysql_er_hospital;
USE uni_mysql_er_hospital;

DROP TABLE IF EXISTS doctor_revenue_summary;
DROP TABLE IF EXISTS bills;
DROP TABLE IF EXISTS appointments;
DROP TABLE IF EXISTS patient_phones;
DROP TABLE IF EXISTS patients;
DROP TABLE IF EXISTS doctors;
DROP TABLE IF EXISTS departments;

-- 1. Strong Entities: departments, doctors, patients
CREATE TABLE departments (
    dept_id INT PRIMARY KEY,
    dept_name VARCHAR(50) NOT NULL UNIQUE,
    floor_no TINYINT NOT NULL
) ENGINE=InnoDB;

CREATE TABLE doctors (
    doctor_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    specialization VARCHAR(50) NOT NULL,
    dept_id INT NOT NULL,
    consultation_fee DECIMAL(8, 2) NOT NULL,
    CONSTRAINT fk_doc_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE patients (
    patient_id INT PRIMARY KEY,
    first_name VARCHAR(30) NOT NULL,
    last_name VARCHAR(30) NOT NULL,
    dob DATE NOT NULL,
    blood_group ENUM('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') NOT NULL
) ENGINE=InnoDB;

-- 2. Multivalued Attribute Mapping: patient_phones
CREATE TABLE patient_phones (
    patient_id INT NOT NULL,
    phone_number CHAR(10) NOT NULL,
    PRIMARY KEY (patient_id, phone_number),
    CONSTRAINT fk_phone_patient
        FOREIGN KEY (patient_id) REFERENCES patients(patient_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 3. M:N Relationship with Attributes: appointments (Doctor <-> Patient)
CREATE TABLE appointments (
    appointment_id INT PRIMARY KEY,
    patient_id INT NOT NULL,
    doctor_id INT NOT NULL,
    appt_date DATE NOT NULL,
    status ENUM('SCHEDULED', 'COMPLETED', 'CANCELLED') NOT NULL DEFAULT 'SCHEDULED',
    CONSTRAINT fk_appt_patient
        FOREIGN KEY (patient_id) REFERENCES patients(patient_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_appt_doctor
        FOREIGN KEY (doctor_id) REFERENCES doctors(doctor_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 4. Weak Entity Mapping: bills (identified by owner patient_id + partial key bill_no)
CREATE TABLE bills (
    patient_id INT NOT NULL,
    bill_no INT NOT NULL,
    appointment_id INT NOT NULL UNIQUE,
    total_amount DECIMAL(10, 2) NOT NULL,
    payment_status ENUM('PENDING', 'PAID') NOT NULL DEFAULT 'PENDING',
    PRIMARY KEY (patient_id, bill_no),
    CONSTRAINT fk_bill_patient
        FOREIGN KEY (patient_id) REFERENCES patients(patient_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_bill_appt
        FOREIGN KEY (appointment_id) REFERENCES appointments(appointment_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 5. Seed 5-6 sample records per table
INSERT INTO departments VALUES
    (1, 'Cardiology', 2),
    (2, 'Orthopedics', 3),
    (3, 'Neurology', 4),
    (4, 'Pediatrics', 1),
    (5, 'General Medicine', 1);

INSERT INTO doctors VALUES
    (101, 'Dr. Anjali Deshmukh', 'Cardiologist', 1, 1200.00),
    (102, 'Dr. Vikram Kulkarni', 'Orthopedic Surgeon', 2, 1000.00),
    (103, 'Dr. Meera Nair', 'Neurologist', 3, 1500.00),
    (104, 'Dr. Rajesh Joshi', 'Pediatrician', 4, 800.00),
    (105, 'Dr. Sneha Patil', 'Physician', 5, 600.00);

INSERT INTO patients VALUES
    (501, 'Aarav', 'Sharma', '1999-05-14', 'O+'),
    (502, 'Priya', 'Verma', '1986-11-22', 'A+'),
    (503, 'Rohan', 'Patil', '2004-02-09', 'B+'),
    (504, 'Kavya', 'Iyer', '1962-08-30', 'AB+'),
    (505, 'Omkar', 'Jadhav', '1992-01-19', 'O-'),
    (506, 'Diya', 'Shah', '2018-07-11', 'B-');

INSERT INTO patient_phones VALUES
    (501, '9876543210'),
    (501, '9123456780'),
    (502, '9988776655'),
    (503, '9765432109'),
    (504, '9654321098'),
    (505, '9543210987');

INSERT INTO appointments VALUES
    (1001, 501, 101, '2026-11-01', 'COMPLETED'),
    (1002, 502, 102, '2026-11-02', 'COMPLETED'),
    (1003, 503, 105, '2026-11-03', 'CANCELLED'),
    (1004, 504, 101, '2026-11-04', 'COMPLETED'),
    (1005, 505, 103, '2026-11-05', 'SCHEDULED'),
    (1006, 506, 104, '2026-11-06', 'COMPLETED');

INSERT INTO bills VALUES
    (501, 1, 1001, 2400.00, 'PAID'),
    (502, 1, 1002, 1800.00, 'PAID'),
    (504, 1, 1004, 3000.00, 'PENDING'),
    (505, 1, 1005, 1500.00, 'PENDING'),
    (506, 1, 1006, 1200.00, 'PAID');

-- 6. Schema evolution via ALTER and multi-table JOIN UPDATE (10% senior citizen discount)
ALTER TABLE doctors
    ADD COLUMN is_available BOOLEAN NOT NULL DEFAULT TRUE;

UPDATE bills b
INNER JOIN patients p ON b.patient_id = p.patient_id
SET b.total_amount = ROUND(b.total_amount * 0.90, 2),
    b.payment_status = 'PAID'
WHERE p.dob < '1966-01-01' AND b.payment_status = 'PENDING';

-- 7. Materialize and Upsert doctor revenue summary
CREATE TABLE doctor_revenue_summary (
    doctor_id INT PRIMARY KEY,
    doctor_name VARCHAR(60) NOT NULL,
    completed_visits INT NOT NULL,
    total_billed DECIMAL(12, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO doctor_revenue_summary (doctor_id, doctor_name, completed_visits, total_billed)
SELECT doctor_id, doctor_name, completed_visits, total_billed
FROM (
    SELECT
        d.doctor_id,
        d.full_name AS doctor_name,
        COUNT(a.appointment_id) AS completed_visits,
        COALESCE(SUM(b.total_amount), 0.00) AS total_billed
    FROM doctors d
    LEFT JOIN appointments a ON d.doctor_id = a.doctor_id AND a.status = 'COMPLETED'
    LEFT JOIN bills b ON a.appointment_id = b.appointment_id
    GROUP BY d.doctor_id, d.full_name
) AS stats
ON DUPLICATE KEY UPDATE
    completed_visits = stats.completed_visits,
    total_billed = stats.total_billed;

-- 8. DELETE cancelled appointment and verify weak-entity cascade on test patient removal
DELETE FROM appointments WHERE status = 'CANCELLED';
DELETE FROM patients WHERE patient_id = 505;

-- 9. Verification queries
SELECT * FROM doctor_revenue_summary ORDER BY total_billed DESC;
SELECT p.patient_id, CONCAT(p.first_name, ' ', p.last_name) AS patient_name, b.bill_no, b.total_amount, b.payment_status
FROM patients p
INNER JOIN bills b ON p.patient_id = b.patient_id
ORDER BY p.patient_id;
