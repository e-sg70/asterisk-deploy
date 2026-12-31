require './asterisk_manager-lib.pl';
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.

=head1 acl_security.pl

Module access control options for asterisk_manager.

=cut

sub acl_security_form
{
my ($access) = @_;
print &ui_table_row($text{'acl_service'},
	&ui_yesno_radio("service", $access->{'service'}));
print &ui_table_row($text{'acl_status'},
	&ui_yesno_radio("status", $access->{'status'}));
print &ui_table_row($text{'acl_endpoints'},
	&ui_yesno_radio("endpoints", $access->{'endpoints'}));
print &ui_table_row($text{'acl_trunks'},
	&ui_yesno_radio("trunks", $access->{'trunks'}));
print &ui_table_row($text{'acl_dialplan'},
	&ui_yesno_radio("dialplan", $access->{'dialplan'}));
print &ui_table_row($text{'acl_security'},
	&ui_yesno_radio("security", $access->{'security'}));
print &ui_table_row($text{'acl_conferences'},
	&ui_yesno_radio("conferences", $access->{'conferences'}));
print &ui_table_row($text{'acl_backup'},
	&ui_yesno_radio("backup", $access->{'backup'}));
print &ui_table_row($text{'acl_firewall'},
	&ui_yesno_radio("firewall", $access->{'firewall'}));
print &ui_table_row($text{'acl_voicemail'},
	&ui_yesno_radio("voicemail", $access->{'voicemail'}));
print &ui_table_row($text{'acl_queues'},
	&ui_yesno_radio("queues", $access->{'queues'}));
print &ui_table_row($text{'acl_ivr'},
	&ui_yesno_radio("ivr", $access->{'ivr'}));
print &ui_table_row($text{'acl_cdr'},
	&ui_yesno_radio("cdr", $access->{'cdr'}));
print &ui_table_row($text{'acl_recordings'},
	&ui_yesno_radio("recordings", $access->{'recordings'}));
print &ui_table_row($text{'acl_configs'},
	&ui_yesno_radio("configs", $access->{'configs'}));
print &ui_table_row($text{'acl_console'},
	&ui_yesno_radio("console", $access->{'console'}));
print &ui_table_row($text{'acl_logs'},
	&ui_yesno_radio("logs", $access->{'logs'}));
}

sub acl_security_save
{
my ($access, $in) = @_;
$access->{'service'} = $in->{'service'};
$access->{'status'} = $in->{'status'};
$access->{'endpoints'} = $in->{'endpoints'};
$access->{'trunks'} = $in->{'trunks'};
$access->{'dialplan'} = $in->{'dialplan'};
$access->{'configs'} = $in->{'configs'};
$access->{'recordings'} = $in->{'recordings'};
$access->{'cdr'} = $in->{'cdr'};
$access->{'backup'} = $in->{'backup'};
$access->{'firewall'} = $in->{'firewall'};
$access->{'voicemail'} = $in->{'voicemail'};
$access->{'queues'} = $in->{'queues'};
$access->{'ivr'} = $in->{'ivr'};
$access->{'conferences'} = $in->{'conferences'};
$access->{'security'} = $in->{'security'};
$access->{'console'} = $in->{'console'};
$access->{'logs'} = $in->{'logs'};
}
