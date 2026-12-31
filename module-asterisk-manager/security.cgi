#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Security center : fail2ban, logger, pjsip anti-scan

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'sec_title'}, "", undef, 1, 1);
&acl_can('security') || &error($text{'eacl'});

my $jail = $config{'fail2ban_jail'} || 'asterisk';

if ($in{'unbanned'}) {
	print &ui_alert(&text('sec_unbanned', &html_escape($in{'unbanned'})),
			'success');
	}
if ($in{'banned'}) {
	print &ui_alert(&text('sec_banned_ok', &html_escape($in{'banned'})),
			'success');
	}
if ($in{'saved'}) {
	print &ui_alert($text{'sec_saved'}, 'success');
	}

# ============ fail2ban status ============
print &ui_subheading($text{'sec_f2b_status'});
if (!&fail2ban_installed()) {
	print &ui_alert($text{'sec_nofail2ban'}, 'warning');
	print &text('sec_install_hint', 'fail2ban'),"<p>\n";
	}
else {
	my $ver = &fail2ban_version();
	print &ui_subheading(&text('sec_f2b_ver', $ver || '?'));
	my $st = &f2b_jail_status($jail);
	if (!defined($st)) {
		print &ui_alert(&text('sec_jail_missing', &html_escape($jail)),
				'warning');
		}
	else {
		my %s = &f2b_parse_status($st);
		# active bans alert - immediate visibility
		if ($s{'banned'} && $s{'ips'} && @{$s{'ips'}}) {
			print &ui_alert(&text('sec_active_bans', $s{'banned'},
				join(", ", @{$s{'ips'}})), 'danger');
		}
		print &ui_columns_start(
			[ $text{'sec_failed'}, $text{'sec_total_failed'},
			  $text{'sec_banned'}, $text{'sec_total_banned'},
			  $text{'sec_files'} ]);
		print &ui_columns_row([
			$s{'failed'}, $s{'total_failed'},
			$s{'banned'}, $s{'total_banned'},
			$s{'files'} ]);
		print &ui_columns_end();

		if ($s{'ips'} && @{$s{'ips'}}) {
			print &ui_columns_start(
				[ $text{'sec_banned_ips'}, "" ]);
			foreach my $ip (@{$s{'ips'}}) {
				print &ui_columns_row([
					$ip,
					&ui_link("unban.cgi?jail=".
						 &urlize($jail)."&ip=".
						 &urlize($ip),
						 $text{'sec_unban'}) ]);
				}
			print &ui_columns_end();
			}
		else {
			print "<p>",$text{'sec_nobanned'},"<p>\n";
			}
		}

	# Manual ban / unban form
	print &ui_form_start("banaction.cgi", "post");
	print &ui_hidden("jail", $jail);
	print &ui_table_start($text{'sec_manual'});
	print &ui_table_row($text{'sec_manual_ip'},
		&ui_textbox("ip", "", 16));
	print &ui_table_row($text{'sec_manual_action'},
		&ui_select("action", "ban",
			[ [ 'ban', $text{'sec_manual_ban'} ],
			  [ 'unban', $text{'sec_manual_unban'} ] ]));
	print &ui_table_end();
	print &ui_form_end([ [ undef, $text{'sec_manual_apply'} ] ]);
	print "<p>".$text{'sec_manual_note'},"<p>\n";
	}

# ============ Whitelist ============
print &ui_subheading($text{'sec_wl'});
print &text('sec_wl_desc'),"<p>\n";
my @wl = &f2b_get_whitelist();
if (@wl) {
	print &ui_columns_start([ $text{'sec_wl_entry'}, $text{'sec_wl_src'},
				  "" ]);
	foreach my $w (@wl) {
		my ($ip, $src) = ref($w) ? @$w : ($w, &f2b_whitelist_file());
		print &ui_columns_row([
			$ip,
			&html_escape($src),
			ref($w) && $w->[1] !~ /asterisk-manager/ ? '' :
			&ui_link("whitelist.cgi?action=del&ip=".&urlize($ip),
				 $text{'del'})
			]);
		}
	print &ui_columns_end();
	}
else {
	print "<p>",$text{'sec_wl_empty'},"<p>\n";
	}
print &ui_form_start("whitelist.cgi", "post");
print &ui_hidden("action", "add");
print &ui_table_start($text{'sec_wl_add'});
print &ui_table_row($text{'sec_wl_entry'},
	&ui_textbox("ip", "", 20)." &nbsp; ".$text{'sec_wl_hint'});
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'sec_wl_addbtn'} ] ]);

	# Jail config summary
	my $js = &f2b_jail_settings($jail);
	if ($js) {
		print &ui_table_start($text{'sec_jail_cfg'});
		print &ui_table_row($text{'sec_enabled'},
			$js->{'enabled'} =~ /^(true|1)$/i ? $text{'yes'} :
							    $text{'no'});
		print &ui_table_row($text{'sec_jail_file'},
			&html_escape($js->{'file'}));
		print &ui_table_row($text{'sec_bantime'},
			$js->{'bantime'} ne '' ? $js->{'bantime'} : 'default');
		print &ui_table_row($text{'sec_findtime'},
			$js->{'findtime'} ne '' ? $js->{'findtime'} :
						  'default');
		print &ui_table_row($text{'sec_maxretry'},
			$js->{'maxretry'} ne '' ? $js->{'maxretry'} :
						  'default');
		print &ui_table_row($text{'sec_logpath'},
			&html_escape($js->{'logpath'} || 'default'));
		print &ui_table_end();
		}

print &ui_hr();

# ============ fail2ban jail form ============
if (&fail2ban_installed()) {
	print &ui_subheading($text{'sec_f2b_form'});
	my $js = &f2b_jail_settings($jail);
	my $logf = $js ? ($js->{'logpath'} || '/var/log/asterisk/messages') :
			 '/var/log/asterisk/messages';
	print &ui_form_start("save_security.cgi", "post");
	print &ui_hidden("form", "fail2ban");
	print &ui_table_start(&text('sec_jail_form', $jail));
	print &ui_table_row($text{'sec_enabled'},
		&ui_yesno_radio("enable",
			$js && $js->{'enabled'} =~ /^(true|1)$/i ? 1 : 0));
	print &ui_table_row($text{'sec_bantime'},
		&ui_textbox("bantime", $js ? $js->{'bantime'} : '86400', 10).
		" &nbsp; ".$text{'sec_bantime_hint'});
	print &ui_table_row($text{'sec_findtime'},
		&ui_textbox("findtime", $js ? $js->{'findtime'} : '600', 10));
	print &ui_table_row($text{'sec_maxretry'},
		&ui_textbox("maxretry", $js ? $js->{'maxretry'} : '5', 6));
	print &ui_table_row($text{'sec_logpath'},
		&ui_textbox("logpath", $logf, 50));
	print &ui_table_row($text{'sec_pjsip_regex'},
		&f2b_filter_has_pjsip() ? $text{'sec_regex_ok'} :
					  $text{'sec_regex_missing'}.
					  "<br>".&ui_checkbox("addregex", 1,
					  $text{'sec_addregex'}, 1));
	print &ui_table_end();
	print &ui_form_end([ [ undef, $text{'save'} ] ]);
	print "<p>".$text{'sec_dropin_note'},"<p>\n";
	print &ui_hr();
	}

# ============ logger form ============
print &ui_subheading($text{'sec_logger'});
my $secok = &logger_has_security();
print &ui_alert($secok ? $text{'sec_logger_ok'} : $text{'sec_logger_bad'},
		$secok ? 'success' : 'warning');
print &ui_form_start("save_security.cgi", "post");
print &ui_hidden("form", "logger");
print &ui_table_start($text{'sec_logger_form'});
if (!$secok) {
	print &ui_table_row(undef,
		&ui_checkbox("enablesec", 1, $text{'sec_enablesec'}, 1));
	}
print &ui_table_row($text{'sec_logger_reload'},
	&ui_checkbox("loggerreload", 1, $text{'sec_logger_reload_d'}, 1));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);
print &ui_hr();

# ============ PJSIP anti-scan form ============
print &ui_subheading($text{'sec_scan'});
my $scan = &get_pjsip_scan_settings();
print &ui_subheading($text{'sec_scan_desc'});
print &ui_form_start("save_security.cgi", "post");
print &ui_hidden("form", "pjsip");
print &ui_table_start($text{'sec_scan'});
print &ui_table_row($text{'sec_scan_count'},
	&ui_textbox("scancount", $scan->{'count'} ne '' ? $scan->{'count'} :
		     100, 6));
print &ui_table_row($text{'sec_scan_period'},
	&ui_textbox("scanperiod", $scan->{'period'} ne '' ? $scan->{'period'} :
		     300, 6));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

&ui_print_footer("index.cgi", $text{'index_return'});
