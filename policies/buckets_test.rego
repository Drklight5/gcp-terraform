package main

test_bucket_enforced_pasa if {
	p := plan("google_storage_bucket", {"public_access_prevention": "enforced"})
	count(denials("bucket-public-access", p)) == 0
}

test_bucket_inherited_se_rechaza if {
	p := plan("google_storage_bucket", {"public_access_prevention": "inherited"})
	count(denials("bucket-public-access", p)) == 1
}

test_bucket_sin_atributo_se_rechaza if {
	p := plan_unknown("google_storage_bucket", {}, {"public_access_prevention": true})
	count(denials("bucket-public-access", p)) == 1
}
