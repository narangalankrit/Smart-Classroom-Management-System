-- Reconstructed from Phase 4 report; run after Alankrit_Phase3.sql.
USE smart_classroom;
DROP PROCEDURE IF EXISTS Student_Attendance_Report;
DROP PROCEDURE IF EXISTS Student_Performance_Report;
DROP FUNCTION IF EXISTS Get_Attendance_Percentage;
DROP FUNCTION IF EXISTS Get_Exam_Percentage;
DROP TRIGGER IF EXISTS Check_Assignment_Marks;
DROP TRIGGER IF EXISTS Check_Exam_Marks;
DROP PROCEDURE IF EXISTS Enroll_Student;
DROP PROCEDURE IF EXISTS Record_Attendance;
DELIMITER $$
CREATE PROCEDURE Student_Attendance_Report()
BEGIN
 DECLARE done INT DEFAULT 0;
 DECLARE sid INT;
 DECLARE sname VARCHAR(101);
 DECLARE total, attended INT;
 DECLARE cur CURSOR FOR SELECT Student_ID, CONCAT(First_Name,' ',Last_Name) FROM Student;
 DECLARE CONTINUE HANDLER FOR NOT FOUND SET done=1;
 DROP TEMPORARY TABLE IF EXISTS Attendance_Report;
 CREATE TEMPORARY TABLE Attendance_Report(Student_ID INT, Student_Name VARCHAR(101), Total_Classes INT, Attended_Classes INT, Attendance_Percentage DECIMAL(5,2));
 OPEN cur;
 report_loop: LOOP
  FETCH cur INTO sid,sname;
  IF done THEN LEAVE report_loop; END IF;
  SELECT COUNT(*), COUNT(CASE WHEN Attendance_Status IN ('Present','Late') THEN 1 END) INTO total,attended FROM Attendance WHERE Student_ID=sid;
  INSERT INTO Attendance_Report VALUES(sid,sname,total,attended,attended*100.0/NULLIF(total,0));
 END LOOP;
 CLOSE cur;
 SELECT * FROM Attendance_Report ORDER BY Student_ID;
END$$
CREATE PROCEDURE Student_Performance_Report()
BEGIN
 DECLARE done INT DEFAULT 0;
 DECLARE sid INT;
 DECLARE sname VARCHAR(101);
 DECLARE obtained, maximum DECIMAL(12,2);
 DECLARE cur CURSOR FOR SELECT Student_ID, CONCAT(First_Name,' ',Last_Name) FROM Student;
 DECLARE CONTINUE HANDLER FOR NOT FOUND SET done=1;
 DROP TEMPORARY TABLE IF EXISTS Performance_Report;
 CREATE TEMPORARY TABLE Performance_Report(Student_ID INT, Student_Name VARCHAR(101), Total_Marks DECIMAL(12,2), Maximum_Marks DECIMAL(12,2), Percentage DECIMAL(5,2));
 OPEN cur;
 report_loop: LOOP
  FETCH cur INTO sid,sname;
  IF done THEN LEAVE report_loop; END IF;
  SELECT COALESCE(SUM(r.Marks_Obtained),0),COALESCE(SUM(e.Maximum_Marks),0) INTO obtained,maximum FROM Result r JOIN Examination e USING(Exam_ID) WHERE r.Student_ID=sid AND r.Result_Status='Published' AND r.Marks_Obtained IS NOT NULL;
  INSERT INTO Performance_Report VALUES(sid,sname,obtained,maximum,obtained*100.0/NULLIF(maximum,0));
 END LOOP;
 CLOSE cur;
 SELECT * FROM Performance_Report ORDER BY Student_ID;
END$$
CREATE FUNCTION Get_Attendance_Percentage(sid INT) RETURNS DECIMAL(5,2)
NOT DETERMINISTIC READS SQL DATA
BEGIN
 DECLARE total, attended INT;
 SELECT COUNT(*),COUNT(CASE WHEN Attendance_Status IN ('Present','Late') THEN 1 END) INTO total,attended FROM Attendance WHERE Student_ID=sid;
 RETURN attended*100.0/NULLIF(total,0);
END$$
CREATE FUNCTION Get_Exam_Percentage(sid INT,eid INT) RETURNS DECIMAL(5,2)
NOT DETERMINISTIC READS SQL DATA
BEGIN
 RETURN (SELECT r.Marks_Obtained*100.0/NULLIF(e.Maximum_Marks,0) FROM Result r JOIN Examination e USING(Exam_ID) WHERE r.Student_ID=sid AND r.Exam_ID=eid);
END$$
CREATE TRIGGER Check_Assignment_Marks BEFORE INSERT ON Submission FOR EACH ROW
BEGIN
 DECLARE max_marks DECIMAL(7,2);
 SELECT Maximum_Marks INTO max_marks FROM Assignment WHERE Assignment_ID=NEW.Assignment_ID;
 IF NEW.Obtained_Marks<0 OR NEW.Obtained_Marks>max_marks THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Invalid assignment marks'; END IF;
END$$
CREATE TRIGGER Check_Exam_Marks BEFORE INSERT ON Result FOR EACH ROW
BEGIN
 DECLARE max_marks DECIMAL(7,2);
 SELECT Maximum_Marks INTO max_marks FROM Examination WHERE Exam_ID=NEW.Exam_ID;
 IF NEW.Marks_Obtained<0 OR NEW.Marks_Obtained>max_marks THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Invalid examination marks'; END IF;
END$$
CREATE PROCEDURE Enroll_Student(IN sid INT, IN cid INT, IN sem INT, IN yr VARCHAR(9))
BEGIN
 DECLARE msg TEXT;
 DECLARE EXIT HANDLER FOR 1062 BEGIN ROLLBACK; SELECT 'Error: Student already enrolled' AS Message; END;
 DECLARE EXIT HANDLER FOR 1452 BEGIN ROLLBACK; SELECT 'Error: Invalid student or course' AS Message; END;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 msg=MESSAGE_TEXT; ROLLBACK; SELECT CONCAT('Error: ',msg) AS Message; END;
 START TRANSACTION;
 IF sem IS NULL OR sem NOT BETWEEN 1 AND 12 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Invalid semester'; END IF;
 INSERT INTO Enrollment(Student_ID,Course_ID,Enrollment_Date,Semester,Academic_Year,Enrollment_Status) VALUES(sid,cid,CURDATE(),sem,yr,'Active');
 COMMIT;
 SELECT 'Student enrolled successfully' AS Message;
END$$
CREATE PROCEDURE Record_Attendance(IN sid INT, IN schid INT, IN stat VARCHAR(20), IN remark VARCHAR(255))
BEGIN
 DECLARE msg TEXT;
 DECLARE EXIT HANDLER FOR 1062 BEGIN ROLLBACK; SELECT 'Error: Attendance already recorded' AS Message; END;
 DECLARE EXIT HANDLER FOR 1452 BEGIN ROLLBACK; SELECT 'Error: Invalid student or schedule' AS Message; END;
 DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN GET DIAGNOSTICS CONDITION 1 msg=MESSAGE_TEXT; ROLLBACK; SELECT CONCAT('Error: ',msg) AS Message; END;
 START TRANSACTION;
 IF stat IS NULL OR stat NOT IN ('Present','Absent','Late') THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Invalid attendance status'; END IF;
 INSERT INTO Attendance(Student_ID,Schedule_ID,Attendance_Status,Recorded_Time,Remarks) VALUES(sid,schid,stat,NOW(),remark);
 COMMIT;
 SELECT 'Attendance recorded successfully' AS Message;
END$$
DELIMITER ;
CALL Student_Attendance_Report();
CALL Student_Performance_Report();
SELECT Student_ID,First_Name,Last_Name,Get_Attendance_Percentage(Student_ID) AS Attendance_Percentage FROM Student;
SELECT Student_ID,Exam_ID,Get_Exam_Percentage(Student_ID,Exam_ID) AS Percentage FROM Result;
-- Run these optional tests individually; some intentionally raise errors.
-- INSERT INTO Submission VALUES (3,1,2,'2026-11-26','10:00:00','normalization.pdf',15,'Submitted','Good work');
-- INSERT INTO Submission VALUES (4,2,2,'2026-11-26','11:00:00','assignment.pdf',50,'Submitted','Checking trigger');
-- INSERT INTO Result VALUES (3,2,1,40,'A','Published','2026-11-26');
-- INSERT INTO Result VALUES (4,2,2,75,'A','Published','2026-11-26');
-- CALL Enroll_Student(2,2,3,'2026-2027');
-- CALL Enroll_Student(2,2,3,'2026-2027');
-- CALL Record_Attendance(2,2,'Present','On time');
-- CALL Record_Attendance(1,1,'Unknown','Testing');
