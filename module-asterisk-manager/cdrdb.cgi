#!/usr/local/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# CDR database deployment: status, one-click install (MariaDB + ODBC + schema)

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'cdrdb_title'}, "", undef, 1, 1);
&acl_can('cdr') || &error($text{'eacl'});

my $dbpass = $in{'dbpass'};
my $modpass = $in{'modpass'};

if ($in{'deploy'}) {
	if ($dbpass eq '' || length($dbpass) < 8) {
		&error(&text('cdrdb_epass'));
		}
	if ($modpass ne '' && length($modpass) < 8) {
		&error(&text('cdrdb_epass'));
		}
	$modpass = $dbpass if ($modpass eq '');
	my ($ok, $err) = &cdrdb_deploy($dbpass, 'webmincdr', $modpass);
	if ($ok) {
		print &ui_alert($text{'cdrdb_deployed'}, 'success');
		}
	else {
		print &ui_alert($err, 'danger');
		}
	}

my $st = &cdrdb_detect();

print &ui_subheading($text{'cdrdb_status'});
print &ui_table_start($text{'cdrdb_component'});
my @rows = (
	[ $text{'cdrdb_mysql'}, $st->{'mariadbd'} ? $text{'cdrdb_yes'} :
				  $text{'cdrdb_no'} ],
	[ $text{'cdrdb_odbcdrv'}, $st->{'odbc_driver'} ? $text{'cdrdb_yes'} :
				  $text{'cdrdb_no'} ],
	[ $text{'cdrdb_dsn'},
	  $st->{'odbcini'} ? ($st->{'dsn'} || '?') : $text{'cdrdb_no'} ],
	[ $text{'cdrdb_dbname'}, $st->{'db_exists'} ? $text{'cdrdb_yes'} :
				  $text{'cdrdb_no'} ],
	[ $text{'cdrdb_table'}, $st->{'table_exists'} ? $text{'cdrdb_yes'} :
				$text{'cdrdb_no'} ],
	[ $text{'cdrdb_rows'}, $st->{'table_exists'} ? ($st->{'rows'} || 0) : '—' ],
	);
if ($st->{'asterisk_up'}) {
	push(@rows, [ $text{'cdrdb_odbcconn'},
		($st->{'odbc_class'} ?
		 $text{'cdrdb_conn_ok'} : $text{'cdrdb_conn_no'}) ]);
	push(@rows, [ $text{'cdrdb_logging'},
		($st->{'cdr_logging'} ? $text{'cdrdb_yes'} : $text{'cdrdb_no'}) ]);
	}
foreach my $r (@rows) {
	print &ui_table_row($r->[0], $r->[1]);
	}
print &ui_table_end();

if ($st->{'table_exists'} && $st->{'odbc_class'} && $st->{'cdr_logging'}) {
	print &ui_alert($text{'cdrdb_all_ok'}, 'success');
	}

print &ui_form_start("cdrdb.cgi", "post");
print &ui_hidden("deploy", "1");
print &ui_table_start($text{'cdrdb_deploy'});
print &ui_table_row($text{'cdrdb_dbpass'},
	&ui_password("dbpass", "", 30)." &nbsp; <small>".
	&html_escape($text{'cdrdb_dbpassdesc'})."</small>");
print &ui_table_row($text{'cdrdb_modpass'},
	&ui_password("modpass", "", 30)." &nbsp; <small>".
	&html_escape($text{'cdrdb_modpassdesc'})."</small>");
print &ui_table_end();
print &ui_form_end([ $text{'cdrdb_btn'} ]);
print "<p><small>".&html_escape($text{'cdrdb_warn'})."</small></p>";

&ui_print_footer("cdr.cgi", $text{'cdr_return'});
