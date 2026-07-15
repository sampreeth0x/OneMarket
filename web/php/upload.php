<?php
// VULNERABLE: accepts ANY file type, including .php -> upload a web shell
$msg = '';
if (!empty($_FILES['file'])) {
  $name = basename($_FILES['file']['name']);
  move_uploaded_file($_FILES['file']['tmp_name'], __DIR__ . '/../uploads/' . $name);
  // Build the URL from the request so the link works whether the site is served
  // at the root (http://onemarketstartup/) or a subfolder (http://host/onemarketstartup/).
  $base = rtrim(dirname(dirname($_SERVER['SCRIPT_NAME'])), '/');
  $url = $base . '/uploads/' . $name;
  $msg = "uploaded to <a href='$url' target=_blank>$url</a>";
}
?>
<h2>Profile Picture Upload (VULNERABLE)</h2>
<form method="post" enctype="multipart/form-data">
  <input type="file" name="file"> <button>Upload</button>
</form>
<p><?php echo $msg; ?></p>